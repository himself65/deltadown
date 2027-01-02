import { Lexer, type Links, type Token, type Tokens } from 'marked';
import { equal, noLinks } from './snapshot.js';

/** A formula. The text between the marks is not Markdown. */
export interface MathToken extends Tokens.Generic {
  type: 'math';
  /** The formula without its marks. While it is open, the part that has arrived. */
  text: string;
  /** True for a formula on lines of its own. */
  display: boolean;
  /** False until the closing marks have arrived. */
  done: boolean;
}

/** `[^label]` in the text. Its note can arrive later, or never. */
export interface FootnoteReferenceToken extends Tokens.Generic {
  type: 'footnoteReference';
  label: string;
  /** Notes are numbered in the order in which the text mentions them. */
  number: number;
}

/** `[^label]: The note.` */
export interface FootnoteToken extends Tokens.Generic {
  type: 'footnote';
  label: string;
  number: number;
  text: string;
  tokens: Token[];
}

export function isMath(token: Token): token is MathToken {
  return token.type === 'math';
}

export function isFootnoteReference(token: Token): token is FootnoteReferenceToken {
  return token.type === 'footnoteReference';
}

export function isFootnote(token: Token): token is FootnoteToken {
  return token.type === 'footnote';
}

/**
 * What a placeholder stands for. A string is text of the document that only looks like a
 * placeholder.
 */
export type Atom = MathToken | FootnoteReferenceToken | FootnoteToken | string;

// Marked reads three private-use characters as letters: `\ue000`, a number and `\ue001` within a
// line. A block is a heading with nothing but `\ue002`, a number and `\ue001`: like a formula or a
// note, a heading ends a paragraph, is one line, and can stand in a list or a quote.
export const inlineAtom = (index: number) => `\ue000${String(index)}\ue001`;
export const blockAtom = (index: number) => `# \ue002${String(index)}\ue001`;

// The last form is the start of a placeholder. Marked can leave one in the `text` of a quote within
// a quote, which it cuts at the wrong place. Nothing stands for it.
const marker = /# \ue002(\d+)\ue001|\ue000(\d+)\ue001|(?:# \ue002|\ue000)\d*/g;
const block = /^\ue002(\d+)\ue001$/;
const hasMarker = /[\ue000\ue002]/;

type Read = (raw: string) => string;
/** What Marked makes of an address or a title. */
const unescaped: Read = (raw) => raw.replace(Lexer.rules.inline.gfm.anyPunctuation, '$1');
/** What Marked makes of a label. It keeps a dotless i, which is an I in capitals. */
const folded: Read = (raw) =>
  raw
    .replace(/[ \t\r\n]+/g, ' ')
    .toLowerCase()
    .replace(/[^\u0131]+/g, (part) => part.toUpperCase().toLowerCase());
/** The fields of a link, an image or a definition that are not the source itself. */
const linkFields: Partial<Record<string, Read>> = {
  href: unescaped,
  title: unescaped,
  tag: folded,
};
// `[text](address)`, `![alt][label]` and `[label]: address`. In `<address>` and in a bare address
// the source is also the address.
const inBrackets = /^ {0,3}!?\[/;

/** The numbers of the placeholders, which are in the order of the text. */
function numbers(raw: string): [first: number, end: number] {
  const number = (at: number) => Number.parseInt(raw.slice(at + 1), 10);
  const first = raw.search(hasMarker);
  if (first < 0) return [0, 0];
  const last = Math.max(raw.lastIndexOf('\ue000'), raw.lastIndexOf('\ue002'));
  return [number(first), number(last) + 1];
}

/** A part of the tokens with its placeholders replaced, and what it was made from. */
interface Copy<T> {
  first: number;
  atoms: Atom[];
  links: Links | undefined;
  next: T;
}

/** Puts the formulas and notes back into the tokens. Tokens without any stay the same objects. */
export class Restorer {
  atoms: Atom[] = [];
  /** The definitions, if one of them has a formula or a note. A link to it then has it too. */
  private links: Links | undefined;
  private readonly copies = new WeakMap<object, Copy<object>>();

  /** Puts them back into the definitions. This has to come before the tokens. */
  define(links: Links): Links {
    const before = this.links;
    this.links = undefined;
    const found = Object.keys(links).some((label) => {
      const link = links[label];
      const [href, title] = [link?.href ?? '', link?.title ?? ''];
      return hasMarker.test(label) || hasMarker.test(href) || hasMarker.test(title);
    });
    if (!found) return links;
    const next = noLinks();
    // The first definition of a label wins.
    for (const [label, link] of Object.entries(links))
      next[this.source(label, folded)] ??= this.copy(link, linkFields);
    this.links = before && equal(before, next) ? before : next;
    return this.links;
  }

  /** The source that the placeholders in this text stand for. */
  private source(text: string, read: Read = (raw) => raw): string {
    if (!hasMarker.test(text)) return text;
    return text.replace(marker, (_, block, inline) => {
      const atom = this.atoms[Number(block ?? inline)] ?? '';
      return read(typeof atom === 'object' ? atom.raw : atom);
    });
  }

  list(tokens: Token[]): Token[] {
    let result: Token[] | undefined;
    for (const [i, token] of tokens.entries()) {
      const next = this.token(token);
      if (next.length === 1 && next[0] === token) result?.push(token);
      else {
        result ??= tokens.slice(0, i);
        for (const token of next) result.push(token);
      }
    }
    return result ?? tokens;
  }

  private token(token: Token): Token[] {
    const { raw } = token;
    if (token.type === 'text' && !token.tokens)
      return hasMarker.test(raw) ? this.text(token as Tokens.Text) : [token];
    const known = this.known(token, raw);
    if (known) return [known];
    const heading = token.type === 'heading' && block.exec((token as Tokens.Heading).text);
    const atom = heading && this.atoms[Number(heading[1])];
    let next: Token;
    if (atom && typeof atom === 'object') {
      // The heading also has the line feeds after it.
      const source = this.source(raw);
      next = source === atom.raw ? atom : { ...atom, raw: source };
    } else {
      next = this.copy(token, inBrackets.test(raw) ? linkFields : {});
    }
    return [this.keep(token, raw, next)];
  }

  /** What a part has become, if everything in it is still the same. */
  private known<T extends object>(part: T, raw: string): T | undefined {
    // A link has the address and the title of its definition, which can be anywhere.
    const linked = !!this.links && raw.includes('[');
    if (!linked && !hasMarker.test(raw)) return part;
    const known = this.copies.get(part) as Copy<T> | undefined;
    if (!known || (linked && known.links !== this.links)) return;
    // A token of Marked stays the same while the formula in it grows.
    const same = known.atoms.every((atom, i) => this.atoms[known.first + i] === atom);
    return same ? known.next : undefined;
  }

  /** Remembers what a part has become. If only other definitions have changed, it is the same. */
  private keep<T extends object>(part: T, raw: string, made: T): T {
    const known = this.copies.get(part) as Copy<T> | undefined;
    const next = [part, known?.next].find((old) => equal(old, made)) ?? made;
    const [first, end] = numbers(raw);
    this.copies.set(part, { first, atoms: this.atoms.slice(first, end), links: this.links, next });
    return next;
  }

  private copy<T extends object>(value: T, reads: typeof linkFields = {}): T {
    const next = { ...value } as Record<string, unknown>;
    for (const [key, field] of Object.entries(next)) {
      if (typeof field === 'string') next[key] = this.source(field, reads[key]);
      else if (key === 'tokens') next[key] = this.list(field as Token[]);
      else if (key === 'items')
        next[key] = (field as Token[]).map((item) => this.token(item)[0] ?? item);
      else if (key === 'header')
        next[key] = Array.isArray(field) ? this.row(field as Tokens.TableCell[]) : field;
      else if (key === 'rows')
        next[key] = (field as Tokens.TableCell[][]).map((row) => this.row(row));
      // The attributes of a tag.
      else if (key === 'attributes') next[key] = this.copy(field as object);
    }
    return next as T;
  }

  private row(row: Tokens.TableCell[]): Tokens.TableCell[] {
    const raw = row.map((cell) => cell.text).join(' ');
    const known = this.known(row, raw);
    if (known) return known;
    const next = row.map(
      (cell) => this.known(cell, cell.text) ?? this.keep(cell, cell.text, this.copy(cell)),
    );
    return this.keep(row, raw, next);
  }

  private text(token: Tokens.Text): Token[] {
    const raws = token.raw.split(marker);
    const texts = token.text.split(marker);
    const result: Token[] = [];
    let raw = '';
    let text = '';
    const flush = () => {
      if (raw) result.push({ ...token, raw, text });
      raw = text = '';
    };
    // Two groups: the pieces of text are at 0, 3, 6 and so on.
    for (let i = 0; i < raws.length; i += 3) {
      raw += raws[i] ?? '';
      text += texts[i] ?? '';
      const index = raws[i + 1] ?? raws[i + 2];
      if (index === undefined) continue;
      const atom = this.atoms[Number(index)] ?? '';
      if (typeof atom === 'string') {
        raw += atom;
        text += atom;
      } else {
        flush();
        result.push(atom);
      }
    }
    flush();
    return result;
  }
}
