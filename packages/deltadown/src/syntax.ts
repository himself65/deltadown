import type { Token } from 'marked';
import { type Atom, blockAtom, inlineAtom } from './atoms.js';

// Formulas and footnotes are no Markdown for Marked. Before it reads the text, each of them is
// replaced by a placeholder that it reads as a word or as a heading, and `Restorer` puts them back
// into the tokens. A text without them is passed on as it is, so nothing here can change how the
// rest of the grammar is read, or how much of it is read again.
//
// The text is replaced from a checkpoint on: before it, nothing can change any more. What comes out
// for the rest can change with the next write, because a mark at the end may still get its partner.

export interface Syntax {
  math: boolean;
  singleDollar: boolean;
  footnotes: boolean;
}

/** An open formula or note that takes whole lines, whatever is in them. */
interface Open {
  index: number;
  kind: 'math' | 'footnote';
  source: string;
  text: string;
  closer: string;
  quotes: number;
  indent: number;
  /** The last line of a note was blank. */
  blank: boolean;
}

/** Everything that the text before a checkpoint decides about the text after it. */
interface State {
  /** Behind the start of a line. */
  mid: boolean;
  quotes: number;
  /** The columns at which the text of the open list items starts. */
  items: readonly number[];
  fence?: { closer: RegExp; quotes: number; indent: number } | undefined;
  open?: Open | undefined;
  atoms: number;
  notes: number;
}

const start: State = { mid: false, quotes: 0, items: [], atoms: 0, notes: 0 };

// A quote, a bullet or a number, with the spaces before it.
const container = /[ \t]*(?:>[ \t]?|(?:[-+*]|\d{1,9}[.)])(?=[ \t]|$))/y;
const fence = /^(?:(`{3,})[^`]*|(~{3,}).*)$/;
const note = /^\[\^([^\s[\]]{1,64})\]:[ \t]*/;
const reference = /\[\^([^\s[\]]{1,64})\]/y;
const partialReference = /\[(?:\^[^\s[\]]{0,64})?$/y;
// A line that starts a block of its own ends a note, like it ends a paragraph.
const startsBlock =
  /^ {0,3}(?:#{1,6}(?:\s|$)|[-+*](?:\s|$)|\d{1,9}[.)](?:\s|$)|>|`{3}|~{3}|\||<|\$\$|\\\[|\[\^)/;
// Up to the next dollar sign, which has to be the closing one.
const singleCloser = /^(?:[^$\\]|\\.)*(?<=[^\s])\$(?![\d$])/;
const noCloser = /^(?:[^$\\]|\\.?)*$/;
const special = /[`\\$[]/g;
// The first characters of a line can still become a bullet, a number, a fence, a formula or a note.
const undecided = /^(?:.{0,3}$|\d{1,9}[.)]?$|\[\^[^\s[\]]{0,64}\]?$)/;

function indentOf(line: string): number {
  let column = 0;
  for (const char of line) {
    if (char === ' ') column++;
    else if (char === '\t') column += 4 - (column % 4);
    else break;
  }
  return column;
}

/** The start of a line: the quotes and list markers, and the columns they take. */
function openLine(line: string, state: State) {
  let at = 0;
  let quotes = 0;
  let column = 0;
  let items = state.items.filter((offset) => offset <= indentOf(line));
  container.lastIndex = 0;
  for (let hit = container.exec(line); hit; hit = container.exec(line)) {
    at = container.lastIndex;
    const mark = hit[0].trim();
    if (mark === '>') {
      quotes++;
      column = 0;
      items =
        quotes <= state.quotes ? state.items.filter((o) => o <= indentOf(line.slice(at))) : [];
    } else {
      const begin = column + indentOf(hit[0]);
      items = items.filter((offset) => offset <= begin);
      const spaces = indentOf(line.slice(at));
      column = begin + mark.length;
      items = [...items, column + (spaces > 4 || at === line.length ? 1 : spaces)];
    }
  }
  const rest = line.slice(at);
  return { at: at + rest.length - rest.trimStart().length, quotes, items };
}

/** The part of a line within its quotes and list items. Undefined if one of them has ended. */
function within(line: string, quotes: number, indent: number): string | undefined {
  let rest = line;
  for (let i = 0; i < quotes; i++) {
    const mark = /^[ \t]*> ?/.exec(rest);
    if (!mark) return;
    rest = rest.slice(mark[0].length);
  }
  if (!rest.trim()) return '';
  if (indentOf(rest) < indent) return;
  let column = 0;
  let at = 0;
  while (column < indent) column += rest[at++] === '\t' ? 4 - (column % 4) : 1;
  return rest.slice(at);
}

/** The position of a closing mark that no backslash escapes. */
function findCloser(text: string, closer: string, from = 0): number {
  for (let at = text.indexOf(closer, from); at >= 0; at = text.indexOf(closer, at + 1)) {
    let slashes = 0;
    while (text[at - 1 - slashes] === '\\') slashes++;
    if (slashes % 2 === 0) return at;
  }
  return -1;
}

/** Reads the text of the note with this number. */
export type ReadNote = (index: number, text: string) => Token[];

export class Rewriter {
  readonly atoms: Atom[];
  readonly numbers = new Map<string, number>();
  private readonly syntax: Syntax;
  readonly read: ReadNote;
  private state = start;
  /** The source from the checkpoint on. */
  private tail = '';

  /** Formulas and notes that are the same as in `atoms` keep their objects. */
  constructor(syntax: Syntax, atoms: Atom[], read: ReadNote) {
    this.syntax = syntax;
    this.atoms = atoms;
    this.read = read;
  }

  /** The text for Marked: `fixed` is final, `rest` can be different after the next write. */
  write(chunk: string): { fixed: string; rest: string } {
    this.tail += chunk;
    const scan = new Scan(this.syntax, this.state, this.tail, this);
    const { at, out, state } = scan.run();
    this.state = state;
    this.tail = this.tail.slice(at);
    return { fixed: scan.out.slice(0, out), rest: scan.out.slice(out) };
  }
}

class Scan {
  out = '';
  private readonly syntax: Syntax;
  private readonly src: string;
  private readonly atoms: Atom[];
  private readonly numbers: Map<string, number>;
  private readonly read: ReadNote;
  private state: State;
  /** Where the text of the line starts, if that is behind the checkpoint. */
  private begin: number | undefined;
  private pos = 0;
  private checkpoint: { at: number; out: number; state: State };

  constructor(
    syntax: Syntax,
    state: State,
    src: string,
    shared: { atoms: Atom[]; numbers: Map<string, number>; read: ReadNote },
  ) {
    this.syntax = syntax;
    this.state = { ...state };
    this.src = src;
    this.atoms = shared.atoms;
    this.numbers = shared.numbers;
    this.read = shared.read;
    this.checkpoint = { at: 0, out: 0, state };
  }

  run() {
    // Notes that were first mentioned behind the checkpoint are counted again.
    for (const [label, number] of this.numbers)
      if (number > this.state.notes) this.numbers.delete(label);
    while (this.pos < this.src.length) this.line();
    return this.checkpoint;
  }

  private settle(at = this.pos, out = this.out.length): void {
    this.checkpoint = { at, out, state: { ...this.state } };
  }

  private line(): void {
    const lf = this.src.indexOf('\n', this.pos);
    const complete = lf >= 0;
    const end = complete ? lf : this.src.length;
    if (!this.state.mid) {
      if (this.state.open) {
        const { open } = this.state;
        if (
          open.kind === 'math' ? this.inMath(open, end, complete) : this.inNote(open, end, complete)
        )
          return;
      } else if (this.state.fence && this.inFence(this.state.fence, end, complete)) return;
      // eslint-disable-next-line @typescript-eslint/no-unnecessary-condition -- The methods above change it.
      if (!this.state.mid && this.startLine(end, complete)) return;
    }
    this.inline(end, complete);
  }

  /** Text that stays as it is, unless it looks like a placeholder. */
  private copy(text: string): void {
    this.out += text.replace(/[\ue000-\ue002]/g, (char) => {
      const index = this.state.atoms++;
      this.set(index, char);
      return inlineAtom(index);
    });
  }

  private endLine(end: number, complete: boolean): void {
    if (complete) this.out += '\n';
    this.pos = complete ? end + 1 : end;
    if (!complete) return;
    this.state.mid = false;
    this.begin = undefined;
    this.settle();
  }

  private inFence(
    { closer, quotes, indent }: NonNullable<State['fence']>,
    end: number,
    complete: boolean,
  ): boolean {
    const line = this.src.slice(this.pos, end);
    const text = within(line, quotes, indent);
    if (text === undefined) {
      this.state.fence = undefined;
      return false;
    }
    if (complete && closer.test(text)) this.state.fence = undefined;
    this.copy(line);
    this.endLine(end, complete);
    return true;
  }

  private inMath(before: Open, end: number, complete: boolean): boolean {
    const open = { ...before };
    const line = this.src.slice(this.pos, end);
    const text = within(line, open.quotes, open.indent);
    if (text === undefined) {
      // The list item or quote has ended, and the formula with it.
      this.finish(open);
      this.out += '\n';
      return false;
    }
    const closer = findCloser(text, open.closer);
    if (closer < 0) {
      this.grow(open, line, text, complete);
      this.pos = complete ? end + 1 : end;
      if (complete) this.settle();
      return true;
    }
    const after = text.slice(closer + open.closer.length);
    open.source += line.slice(0, line.length - after.length);
    open.text += text.slice(0, closer);
    this.finish(open, true);
    this.after(end - after.length, end, complete, open);
    return true;
  }

  /** What follows a formula that started on a line of its own is a new paragraph. */
  private after(at: number, end: number, complete: boolean, open: Open): void {
    if (this.src.slice(at, end).trim()) {
      this.out += `\n${'> '.repeat(open.quotes)}${' '.repeat(open.indent)}`;
      while (/[ \t]/.test(this.src.charAt(at))) at++;
      this.pos = at;
      this.state.mid = true;
    } else {
      this.endLine(end, complete);
    }
  }

  private inNote(before: Open, end: number, complete: boolean): boolean {
    const open = { ...before };
    const line = this.src.slice(this.pos, end);
    if (line.trim() && indentOf(line) < 2 && (open.blank || startsBlock.test(line))) {
      this.finish(open);
      this.out += '\n';
      return false;
    }
    this.grow(open, line, line.replace(/^(?: {1,4}|\t)/, ''), complete);
    if (complete && this.state.open) this.state.open.blank = !line.trim();
    this.pos = complete ? end + 1 : end;
    if (complete) this.settle();
    return true;
  }

  private grow(open: Open, line: string, text: string, complete: boolean): void {
    const lf = complete ? '\n' : '';
    open.source += line + lf;
    open.text += text + lf;
    this.state.open = open;
    this.put(open.index, open);
  }

  /** True if the line is dealt with. */
  private startLine(end: number, complete: boolean): boolean {
    const line = this.src.slice(this.pos, end);
    if (!line.trim()) {
      this.copy(line);
      this.endLine(end, complete);
      return true;
    }
    const { at, quotes, items } = openLine(line, this.state);
    const rest = line.slice(at);
    this.state.quotes = quotes;
    this.state.items = items;
    const indent = items.at(-1) ?? 0;
    const marks = fence.exec(rest);
    if (marks) {
      if (complete) {
        const [char = '', length] = [rest[0], (marks[1] ?? marks[2] ?? '').length];
        const closer = new RegExp(`^ {0,3}${char}{${String(length)},}[ \\t]*$`);
        this.state.fence = { closer, quotes, indent };
      }
      this.copy(line);
      this.endLine(end, complete);
      return true;
    }
    this.copy(line.slice(0, at));
    this.pos += at;
    if (this.syntax.footnotes && !quotes && !items.length && indentOf(line) < 4) {
      const [head, label] = note.exec(rest) ?? [];
      if (head && label) {
        const index = this.state.atoms++;
        const open: Open = {
          index,
          kind: 'footnote',
          source: '',
          text: '',
          closer: label,
          quotes,
          indent: 0,
          blank: false,
        };
        this.out += blockAtom(index);
        this.grow(open, rest, rest.slice(head.length), complete);
        this.pos = complete ? end + 1 : end;
        if (complete) this.settle();
        return true;
      }
    }
    if (this.syntax.math && this.startMath(rest, end, complete, quotes, indent)) return true;
    this.state.mid = true;
    this.begin = this.pos;
    return false;
  }

  private startMath(
    rest: string,
    end: number,
    complete: boolean,
    quotes: number,
    indent: number,
  ): boolean {
    const mark = displayMark(rest);
    if (!mark) return false;
    const { closer } = mark;
    const same = findCloser(rest, closer, 2);
    if (same >= 0 && rest.slice(same + 2).trim()) return false; // part of a sentence
    const index = this.state.atoms;
    const open: Open = {
      index,
      kind: 'math',
      source: '',
      text: '',
      closer,
      quotes,
      indent,
      blank: false,
    };
    if (same >= 0) {
      this.state.atoms++;
      open.source = rest.slice(0, same + 2);
      open.text = rest.slice(2, same);
      this.out += blockAtom(index);
      this.finish(open, true);
      // Spaces after the formula are not part of it.
      this.endLine(end, complete);
      return true;
    }
    if (rest.slice(2).trim()) {
      const found = this.search(this.pos + 2, closer, quotes, indent);
      if (!found) return false;
      this.state.atoms++;
      open.source = this.src.slice(this.pos, found.end);
      open.text = found.text;
      this.out += blockAtom(index);
      if (found.done) {
        this.finish(open, true);
        const lf = this.src.indexOf('\n', found.end);
        this.after(found.end, lf < 0 ? this.src.length : lf, lf >= 0, open);
      } else {
        this.put(index, open);
        this.pos = found.end;
      }
      return true;
    }
    this.state.atoms++;
    this.out += blockAtom(index);
    this.grow(open, rest, '', complete);
    this.pos = complete ? end + 1 : end;
    if (complete) this.settle();
    return true;
  }

  /** Looks for the end of a formula up to the next blank line. */
  private search(from: number, closer: string, quotes: number, indent: number) {
    let text = '';
    for (let at = from; at <= this.src.length; ) {
      const lf = this.src.indexOf('\n', at);
      const end = lf < 0 ? this.src.length : lf;
      const line = this.src.slice(at, end);
      // The marks of a quote or the spaces of an item can still be missing.
      if (at !== from && lf < 0 && !/[^\s>]/.test(line)) return { text, end, done: false };
      const part = at === from ? line : within(line, quotes, indent);
      if (part === undefined || (at !== from && lf >= 0 && !part)) return;
      const hit = findCloser(part, closer);
      if (hit >= 0) {
        const rest = part.length - hit - closer.length;
        return { text: text + part.slice(0, hit), end: end - rest, done: true };
      }
      text += lf < 0 ? part : `${part}\n`;
      if (lf < 0) return { text, end, done: false };
      at = lf + 1;
    }
    return { text, end: this.src.length, done: false };
  }

  private inline(end: number, complete: boolean): void {
    const { src, syntax } = this;
    let from = this.pos;
    // Copies the text up to here, and nothing before it can change.
    const copy = (to: number, final = false) => {
      this.copy(src.slice(from, to));
      from = this.pos = to;
      if (final && !(this.begin !== undefined && undecided.test(src.slice(this.begin, end))))
        this.settle();
    };
    const atom = (to: number, add: (index: number) => void) => {
      const index = this.state.atoms++;
      this.out += inlineAtom(index);
      add(index);
      from = this.pos = to;
    };
    const wait = (at: number) => {
      // The rest of the line depends on what follows.
      copy(at, true);
      copy(end);
    };
    special.lastIndex = this.pos;
    for (let hit = special.exec(src); hit && hit.index < end; hit = special.exec(src)) {
      const at = hit.index;
      const [char] = hit;
      let next = at + 1;
      if (char === '`') {
        while (src[next] === '`') next++;
        const close = closingTicks(src.slice(next, end), next - at);
        // Another backtick can follow the last one.
        if ((close < 0 || next + close === end) && !complete) {
          wait(at);
          return;
        }
        next += Math.max(close, 0);
      } else if (char === '\\') {
        const opener = src[next];
        if (next >= end && !complete) {
          wait(at);
          return;
        }
        next = at + 2;
        if (syntax.math && (opener === '(' || opener === '[')) {
          const result = this.formula(at, opener === '(' ? '\\)' : '\\]', opener === '[', end);
          if (result) {
            copy(at, true);
            atom(result.end, (index) => {
              this.math(index, at, result);
            });
            if (!result.done && !complete) return;
            next = result.end;
            if (next > end) return;
          }
        }
      } else if (char === '$') {
        while (src[next] === '$') next++;
        if (next >= end && !complete && syntax.math) {
          wait(at);
          return;
        }
        if (syntax.math && next - at === 2) {
          const result = this.formula(at, '$$', false, end);
          if (result) {
            copy(at, true);
            atom(result.end, (index) => {
              this.math(index, at, result);
            });
            if (!result.done && !complete) return;
            next = result.end;
            if (next > end) return;
          }
        } else if (syntax.singleDollar && next - at === 1 && !/[\s$]/.test(src.charAt(next))) {
          // As in Pandoc: no space within the marks and no digit after them, so that prices
          // stay text.
          const close = singleCloser.exec(src.slice(next, end));
          const last = close && next + close[0].length === end;
          const open = !close && noCloser.test(src.slice(next, end));
          if ((open || last) && !complete) {
            wait(at);
            return;
          }
          if (close) {
            const result = {
              text: close[0].slice(0, -1),
              end: next + close[0].length,
              display: false,
              done: true,
            };
            copy(at, true);
            atom(result.end, (index) => {
              this.math(index, at, result);
            });
            next = result.end;
          }
        }
      } else if (char === '[') {
        reference.lastIndex = partialReference.lastIndex = at;
        const label = syntax.footnotes && reference.exec(src)?.[1];
        if (label) {
          next = reference.lastIndex;
          copy(at, true);
          atom(next, (index) => {
            const raw = src.slice(at, next);
            this.set(index, {
              type: 'footnoteReference',
              raw,
              label,
              number: this.number(label),
            });
          });
        } else if (syntax.footnotes && !complete && partialReference.test(src)) {
          wait(at);
          return;
        }
      }
      special.lastIndex = next;
    }
    copy(end, true);
    this.endLine(end, complete);
  }

  private formula(at: number, closer: string, display: boolean, end: number) {
    const same = findCloser(this.src.slice(at + 2, end), closer);
    if (same >= 0) {
      const text = this.src.slice(at + 2, at + 2 + same);
      return { text, end: at + 4 + same, display, done: true };
    }
    if (closer === '\\)') {
      if (this.src.length > end) return;
      return { text: this.src.slice(at + 2), end, display, done: false };
    }
    const { quotes, items } = this.state;
    const found = this.search(at + 2, closer, quotes, items.at(-1) ?? 0);
    return found && { ...found, display: display || found.end > end };
  }

  private math(
    index: number,
    at: number,
    { text, end, display, done }: { text: string; end: number; display: boolean; done: boolean },
  ): void {
    const raw = this.src.slice(at, end);
    this.set(index, { type: 'math', raw, text: formulaText(text, done), display, done });
  }

  private finish(open: Open, done = false): void {
    this.put(open.index, open, done, true);
    this.state.open = undefined;
  }

  private put(index: number, open: Open, done = false, ended = false): void {
    const raw = ended && !done ? open.source.replace(/\n$/, '') : open.source;
    if (open.kind === 'math') {
      const text = formulaText(open.text, done);
      this.set(index, { type: 'math', raw, text, display: true, done });
      return;
    }
    const label = open.closer;
    const text = open.text.trimEnd();
    this.set(index, {
      type: 'footnote',
      raw,
      label,
      number: this.number(label),
      text,
      tokens: this.read(index, text),
    });
  }

  private number(label: string): number {
    let number = this.numbers.get(label);
    if (!number) {
      number = ++this.state.notes;
      this.numbers.set(label, number);
    }
    return number;
  }

  /** Keeps the object while the formula or note is the same. */
  private set(index: number, atom: Atom): void {
    const old = this.atoms[index];
    if (
      typeof old === 'object' &&
      typeof atom === 'object' &&
      old.type === atom.type &&
      old.raw === atom.raw &&
      old.text === atom.text &&
      old.done === atom.done &&
      old.display === atom.display &&
      old.number === atom.number
    )
      return;
    this.atoms[index] = atom;
  }
}

function displayMark(rest: string) {
  if (rest.startsWith('$$') && rest[2] !== '$') return { closer: '$$' };
  if (rest.startsWith('\\[')) return { closer: '\\]' };
  return;
}

/** The position after the run of backticks that ends the code, or -1. */
function closingTicks(text: string, length: number): number {
  for (const { 0: run, index } of text.matchAll(/`+/g))
    if (run.length === length) return index + length;
  return -1;
}

/** Without the spaces around it, and without the first half of the closing marks. */
function formulaText(text: string, done: boolean): string {
  return (done ? text : text.replace(/(?:\$|(?<!\\)\\)$/, '')).trim();
}
