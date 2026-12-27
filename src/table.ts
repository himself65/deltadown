import { Lexer, type Links, type Token, type Tokens, type TokensList } from 'marked';
import { plainSpans } from './inline.js';
import { equal, isToken, withLinks } from './snapshot.js';
import type { LexerStats } from './types.js';

export interface OpenTable {
  kind: 'table';
  token: Tokens.Table;
  header: string;
  sealed: string;
  pending: string;
  /** Completed data rows, excluding a possible partial row. */
  rows: number;
  // Bounded and per open table. Definitions and HTML invalidate this state.
  formatted?: Map<string, Token[]>;
}

const blankRow = /^[^\S\n]+$/m;

export function classifyTable(token: Tokens.Table): OpenTable | undefined {
  const { raw } = token;
  if (raw.includes('<') || blankRow.test(raw)) return;
  const body = raw.indexOf('\n', raw.indexOf('\n') + 1) + 1;
  if (!body) return;
  const complete = raw.lastIndexOf('\n') + 1;
  return {
    kind: 'table',
    token,
    header: raw.slice(0, body),
    sealed: raw.slice(0, complete),
    pending: raw.slice(complete),
    rows: token.rows.length - Number(complete < raw.length),
  };
}

type Inline = (source: string) => Token[];

function cellTokens(text: string, inline: Inline, state: OpenTable): Token[] {
  const plain = plainSpans(text);
  if (plain) return plain;
  if (text.length > 256) return inline(text);
  state.formatted ??= new Map();
  const cache = state.formatted;
  const cached = cache.get(text);
  if (cached) return cached;
  const result = inline(text);
  if (cache.size >= 128) cache.clear();
  cache.set(text, result);
  return result;
}

// A pipe following an odd run of backslashes is literal. Consume one
// backslash, preserving the remainder for the inline pass.
function splitRow(row: string): string[] {
  if (!row.includes('\\|')) return row.split('|');
  const parts: string[] = [];
  let start = 0;
  for (let i = row.indexOf('|'); i >= 0; i = row.indexOf('|', i + 1)) {
    let j = i;
    while (j > 0 && row.charCodeAt(j - 1) === 92) j--;
    if ((i - j) % 2) continue;
    parts.push(row.slice(start, i).replace(/\\\|/g, '|'));
    start = i + 1;
  }
  parts.push(row.slice(start).replace(/\\\|/g, '|'));
  return parts;
}

function cells(
  row: string,
  state: OpenTable,
  old: Tokens.TableCell[] | undefined,
  inline: Inline,
): Tokens.TableCell[] {
  const parts = splitRow(row);
  const align = state.token.align;
  const start = parts[0]?.trim() ? 0 : 1;
  const result: Tokens.TableCell[] = [];
  let same = !!old;
  for (const [i, a] of align.entries()) {
    const text = parts[start + i]?.trim() ?? '';
    const previous = old?.[i];
    if (previous && text === previous.text) result.push(previous);
    else {
      same = false;
      result.push({ text, tokens: cellTokens(text, inline, state), header: false, align: a });
    }
  }
  return same && old ? old : result;
}

function continueTable(
  state: OpenTable,
  chunk: string,
  tail: string,
  inline: Inline,
  links: Links,
  stats: LexerStats,
) {
  // Let Marked decide if the whole suffix still belongs to the table.
  // A fixed valid header avoids re-tokenizing arbitrary column names.
  const probe = `x\n:-\n${tail}`;
  stats.tableUnits += probe.length;
  if (Lexer.rules.block.gfm.table.exec(probe)?.[3] !== tail) return;
  const rows = state.token.rows.slice(0, state.rows);
  let start = 0;
  while (start < tail.length) {
    const lf = tail.indexOf('\n', start);
    const row = lf < 0 ? tail.slice(start) : tail.slice(start, lf);
    rows.push(cells(row, state, state.token.rows[rows.length], inline));
    if (lf < 0) break;
    start = lf + 1;
  }
  const token = { ...state.token, raw: state.token.raw + chunk, rows };
  const pending = tail.slice(start);
  const next: OpenTable = {
    ...state,
    token,
    sealed: state.sealed + tail.slice(0, start),
    pending,
    rows: rows.length - Number(!!pending),
  };
  return { tokens: withLinks([token], links), next };
}

// A possible interruption goes back to the block lexer with the original
// header and the live suffix. Keep ownership of blank lines with Marked.
export function extendTable(
  state: OpenTable,
  chunk: string,
  lex: (source: string) => TokensList,
  inline: Inline,
  links: Links,
  stats: LexerStats,
): { tokens: TokensList; next?: OpenTable } | undefined {
  const tail = state.pending + chunk;
  if (chunk.includes('<') || blankRow.test(tail)) return;
  // A blank line already rules out uninterrupted table growth. Skip
  // the recognition probe and let Marked assign the terminating LF.
  if (!tail.includes('\n\n')) {
    const continued = continueTable(state, chunk, tail, inline, links, stats);
    if (continued) return continued;
  }
  const tokens = lex(state.header + tail);
  const changed = tokens[0];
  if (!isToken(changed, 'table')) return;
  const n = state.header.length;
  // At a blank line Marked gives the terminating newlines to a space
  // token, even when the shortened table contains only the delimiter.
  if (changed.raw.length < n && changed.raw !== state.header.slice(0, -1)) return;
  const raw =
    changed.raw.length < n ? state.sealed.slice(0, -1) : state.sealed + changed.raw.slice(n);
  const rows = state.token.rows.slice(0, state.rows);
  // The open row may have gained only a closing pipe or newline.
  const pendingRow = state.token.rows[state.rows];
  if (state.pending && pendingRow && equal(pendingRow, changed.rows[0])) {
    changed.rows[0] = pendingRow;
  }
  for (const row of changed.rows) rows.push(row);
  const token = { ...state.token, raw, rows };
  tokens[0] = token;
  if (tokens.length !== 1 || changed.raw.length !== n + tail.length) return { tokens };
  const edge = tail.lastIndexOf('\n') + 1;
  return {
    tokens,
    next: {
      kind: 'table',
      token,
      header: state.header,
      sealed: state.sealed + tail.slice(0, edge),
      pending: tail.slice(edge),
      rows: rows.length - Number(edge < tail.length),
    },
  };
}
