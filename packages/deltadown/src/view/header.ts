import type { Token, Tokens } from 'marked';
import { isFootnoteReference, isMath, isPendingTag, isTag } from '../index.js';

// A table is a paragraph for Marked until the line below its header is complete. Its cells are cut
// out of the tokens of this paragraph, so that links, tags and formulas in them stay what they are.

export const text = (text: string): Tokens.Text => ({
  type: 'text',
  raw: text,
  text,
  escaped: false,
});
export const raw = (tokens: Token[]) => tokens.map((token) => token.raw).join('');

/** A pipe in one of these does not end a cell. */
const isWhole = (token: Token) =>
  isTag(token) || isPendingTag(token) || isMath(token) || isFootnoteReference(token);

/**
 * The tokens before and after one character. Marked looks for cells before it looks for formatting,
 * so formatting with this character in it is only text. Undefined if the character ends nothing.
 */
function cut(tokens: Token[], at: number): [Token[], Token[]] | undefined {
  let start = 0;
  for (const [i, token] of tokens.entries()) {
    const end = start + token.raw.length;
    if (at < end) {
      if (isWhole(token)) return;
      const [before, after] = [tokens.slice(0, i), tokens.slice(i + 1)];
      if (token.type === 'text') {
        const [left, right] = [token.raw.slice(0, at - start), token.raw.slice(at - start + 1)];
        return [
          [...before, text(left)],
          [text(right), ...after],
        ];
      }
      const inside = 'tokens' in token ? (token.tokens ?? []) : [];
      const from = token.raw.indexOf(raw(inside));
      const parts =
        inside.length && from >= 0
          ? [
              text(token.raw.slice(0, from)),
              ...inside,
              text(token.raw.slice(from + raw(inside).length)),
            ]
          : [text(token.raw)];
      return cut([...before, ...parts, ...after], at);
    }
    start = end;
  }
  return;
}

const pipe = /(?<=(?<!\\)(?:\\\\)*)\|/g;

function readCells(line: Token[]): Token[][] {
  const cells: Token[][] = [];
  let rest = line;
  let start = 0;
  for (const { index } of raw(line).matchAll(pipe)) {
    const parts = cut(rest, index - start);
    if (!parts) continue;
    cells.push(parts[0]);
    rest = parts[1];
    start = index + 1;
  }
  return [...cells.slice(1), rest];
}

/** Without the spaces around it. A pipe that is escaped for the table is only a pipe. */
function trim(cell: Token[]): Token[] {
  const tokens: Token[] = [];
  for (const token of cell) {
    const last = tokens.at(-1);
    if (token.type === 'codespan')
      tokens.push({ ...token, text: (token as Tokens.Codespan).text.replaceAll('\\|', '|') });
    else if (token.type !== 'text' || isPendingTag(token)) tokens.push(token);
    else if (last?.type === 'text') tokens[tokens.length - 1] = text(last.raw + token.raw);
    else tokens.push(text(token.raw));
  }
  const [first, last] = [0, tokens.length - 1];
  for (const [i, token] of tokens.entries()) {
    if (token.type !== 'text' || isPendingTag(token)) continue;
    let source = token.raw.replaceAll('\\|', '|');
    if (i === first) source = source.trimStart();
    if (i === last) source = source.trimEnd();
    tokens[i] = text(source);
  }
  return tokens.filter((token) => token.raw);
}

const startsRow = /^ {0,3}\|/;

export interface OpenHeader {
  /** The lines of the paragraph above the table. */
  before: Token[];
  cells: Token[][];
  /** The last cell can still grow. */
  open: boolean;
}

/** The header of a table, if the last line of this paragraph can be one. */
export function openHeader(block: Tokens.Paragraph | Tokens.Text): OpenHeader | undefined {
  const { tokens } = block;
  const source = block.raw.endsWith('\n') ? block.raw.slice(0, -1) : block.raw;
  const start = source.lastIndexOf('\n') + 1;
  if (!tokens || !startsRow.test(source.slice(start))) return;
  // The line above starts with a pipe too and was no header, so this one is hardly one either.
  if (start && startsRow.test(source.slice(source.lastIndexOf('\n', start - 2) + 1))) return;
  const all = raw(tokens);
  const lf = all.lastIndexOf('\n');
  // A tag can go over several lines.
  const [before, line] = (lf < 0 ? [[], tokens] : cut(tokens, lf)) ?? [];
  if (!before || !line) return;
  const cells = readCells(line);
  const closed = cells.length > 1 && !raw(cells.at(-1) ?? []).trim();
  if (closed) cells.pop();
  return { before, cells: cells.map(trim), open: !closed && source === block.raw };
}
