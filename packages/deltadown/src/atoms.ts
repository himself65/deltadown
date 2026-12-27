import type { Token, Tokens } from 'marked';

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

const marker = /# \ue002(\d+)\ue001|\ue000(\d+)\ue001/g;
const block = /^\ue002(\d+)\ue001$/;
const hasMarker = /[\ue000\ue002]/;

/** Puts the formulas and notes back into the tokens. Tokens without any stay the same objects. */
export class Restorer {
  atoms: Atom[] = [];
  private readonly cache = new WeakMap<Token, { first: number; atoms: Atom[]; next: Token }>();

  /** The source that the placeholders in this text stand for. */
  source(text: string): string {
    if (!hasMarker.test(text)) return text;
    return text.replace(marker, (_, block, inline) => {
      const atom = this.atoms[Number(block ?? inline)];
      return typeof atom === 'object' ? atom.raw : (atom ?? '');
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
    if (!hasMarker.test(token.raw)) return [token];
    if (token.type === 'text' && !token.tokens) return this.text(token as Tokens.Text);
    // A token of Marked stays the same while the formula in it grows.
    const known = this.cache.get(token);
    if (known?.atoms.every((atom, i) => this.atoms[known.first + i] === atom)) return [known.next];
    const heading = token.type === 'heading' && block.exec((token as Tokens.Heading).text);
    const atom = heading && this.atoms[Number(heading[1])];
    let next: Token;
    if (atom && typeof atom === 'object') {
      // The heading also has the line feeds after it.
      const raw = this.source(token.raw);
      next = raw === atom.raw ? atom : { ...atom, raw };
    } else {
      next = this.copy(token);
    }
    // Placeholders are numbered in the order of the text.
    const { raw } = token;
    const first = Number.parseInt(raw.slice(raw.search(hasMarker) + 1), 10);
    const at = Math.max(raw.lastIndexOf('\ue000'), raw.lastIndexOf('\ue002'));
    const last = Number.parseInt(raw.slice(at + 1), 10);
    this.cache.set(token, { first, atoms: this.atoms.slice(first, last + 1), next });
    return [next];
  }

  private copy<T extends object>(value: T): T {
    const next = { ...value } as Record<string, unknown>;
    for (const [key, field] of Object.entries(next)) {
      if (typeof field === 'string') next[key] = this.source(field);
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
    return row.some((cell) => hasMarker.test(cell.text))
      ? row.map((cell) => (hasMarker.test(cell.text) ? this.copy(cell) : cell))
      : row;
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
