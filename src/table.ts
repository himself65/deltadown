import type { Tokens, TokensList } from 'marked';
import { equal, isToken } from './snapshot.js';

export interface OpenTable {
  kind: 'table';
  token: Tokens.Table;
  header: string;
  sealed: string;
  pending: string;
  /** Completed data rows, excluding a possible partial row. */
  rows: number;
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

// Ask the actual GFM lexer to recognize every changed row, including pipes
// inside code, escapes, alignments, and any block interrupting the table.
// Never expose the synthetic header in the output or edit an old snapshot.
export function extendTable(
  state: OpenTable,
  chunk: string,
  lex: (source: string) => TokensList,
): { tokens: TokensList; next?: OpenTable } | undefined {
  const tail = state.pending + chunk;
  if (chunk.includes('<') || blankRow.test(tail)) return;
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
