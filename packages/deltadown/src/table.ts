import { Lexer, type Links, type Token, type Tokens, type TokensList } from 'marked';
import { plainSpans } from './blocks.js';
import { equal, isToken, withLinks } from './snapshot.js';
import { simpleSpans } from './spans.js';
import type { LexerStats } from './types.js';

export interface OpenTable {
  kind: 'table';
  token: Tokens.Table;
  header: string;
  hasLinks: boolean;
  pending: string;
  /** Completed data rows, excluding a possible partial row. */
  rows: number;
  // Bounded and per open table. Definitions and HTML invalidate this state.
  cells?: Partial<
    Record<NonNullable<Tokens.TableCell['align']> | 'none', Map<string, Tokens.TableCell>>
  >;
}

// Other white space, such as a full-width space, belongs to the cell.
function trim(row: string, from: number, to: number): string {
  let start = from;
  let end = to;
  while (start < end && (row[start] === ' ' || row[start] === '\t')) start++;
  while (end > start && (row[end - 1] === ' ' || row[end - 1] === '\t')) end--;
  return row.slice(start, end);
}

const blankRow = /^[^\S\n]+$/m;

export function classifyTable(
  token: Tokens.Table,
  hasLinks: boolean,
  tags: boolean,
): OpenTable | undefined {
  const { raw } = token;
  if ((tags ? /<a/i.test(raw) : raw.includes('<')) || blankRow.test(raw)) return;
  const body = raw.indexOf('\n', raw.indexOf('\n') + 1) + 1;
  if (!body) return;
  const complete = raw.lastIndexOf('\n') + 1;
  return {
    kind: 'table',
    token,
    header: raw.slice(0, body),
    hasLinks,
    pending: raw.slice(complete),
    rows: token.rows.length - Number(complete < raw.length),
  };
}

type Inline = (source: string) => Token[];

function cell(
  state: OpenTable,
  text: string,
  align: Tokens.TableCell['align'],
  inline: Inline,
): Tokens.TableCell {
  // Cache by actual cell semantics. All rows of the current table have
  // the same dictionary and start in neutral inline state. Never share
  // a cell across alignments, even when the source is identical.
  const key = align ?? 'none';
  state.cells ??= {};
  const byAlign = state.cells;
  const cached = byAlign[key]?.get(text);
  if (cached) return cached;
  const plain = plainSpans(text);
  const tokens =
    plain ??
    (!state.hasLinks && text.length <= 256 ? simpleSpans(text) : undefined) ??
    inline(text);
  const result = { text, tokens, header: false, align };
  if (text.length <= 256 && !plain) {
    byAlign[key] ??= new Map();
    const cache = byAlign[key];
    if (cache.size >= 64) cache.clear();
    cache.set(text, result);
  }
  return result;
}

function cells(
  row: string,
  state: OpenTable,
  old: Tokens.TableCell[] | undefined,
  inline: Inline,
): Tokens.TableCell[] {
  const align = state.token.align;
  const result: Tokens.TableCell[] = [];
  let same = !!old;
  let offset = row.charCodeAt(0) === 124 ? 1 : 0;
  // Skip one leading blank field. Keep scanning only up to the
  // header width, padding absent cells with empty strings.
  let i = offset ? 0 : -1;
  while (i < align.length) {
    let text = '';
    if (offset < row.length) {
      let end = row.indexOf('|', offset);
      let escaped = false;
      while (end > offset && row.charCodeAt(end - 1) === 92) {
        let j = end - 1;
        while (j > offset && row.charCodeAt(j - 1) === 92) j--;
        if ((end - j) % 2 === 0) break;
        escaped = true;
        end = row.indexOf('|', end + 1);
      }
      text = trim(row, offset, end < 0 ? row.length : end);
      if (escaped) text = text.replace(/\\\|/g, '|');
      offset = end < 0 ? row.length : end + 1;
    }
    if (i === -1) {
      i = 0;
      if (!text) continue;
    }
    const previous = old?.[i];
    if (previous?.text === text) result.push(previous);
    else {
      same = false;
      result.push(cell(state, text, align[i] ?? null, inline));
    }
    i++;
  }
  return same && old ? old : result;
}

function continueTable(
  state: OpenTable,
  chunk: string,
  tail: string,
  inline: Inline,
  links: Links,
) {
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
  tags: boolean,
  independent: boolean,
): { tokens: TokensList; next?: OpenTable } | undefined {
  const tail = state.pending + chunk;
  // With literal tags, let the configured block tokenizer split the
  // current row. Earlier rows stay independent unless an HTML anchor
  // can carry its link state across jobs. Check split openers as well.
  const markup = tags && tail.includes('<');
  if (markup ? /<a/i.test(tail) : chunk.includes('<')) return;
  // Pipe-led lines cannot interrupt the table. Marked matches row
  // text with dot, so Unicode line separators still require its rule.
  if (!markup && tail.startsWith('|') && !/[\u2028\u2029]|\n(?!\||$)/.test(tail)) {
    return continueTable(state, chunk, tail, inline, links);
  }
  // The final pipe row and a following blank separator can arrive
  // together. Finish only that row and start the block lexer after
  // the gap. Any markup, ambiguous whitespace or extra row falls back.
  if (independent && !markup && state.pending.startsWith('|')) {
    const lf = chunk.indexOf('\n');
    if (
      lf >= 0 &&
      chunk[lf + 1] === '\n' &&
      /\S/.test(chunk.charAt(lf + 2)) &&
      !/[\u2028\u2029]/.test(tail) &&
      !state.token.raw.includes('<')
    ) {
      const row = state.pending + chunk.slice(0, lf);
      const table = continueTable(state, chunk.slice(0, lf), row, inline, links);
      const tokens = lex(chunk.slice(lf + 2));
      tokens.unshift(table.next.token, { type: 'space', raw: '\n\n' });
      return { tokens };
    }
  }
  if (blankRow.test(tail)) return;
  // For other lines check the entire suffix under a fixed valid header.
  // Let Marked assign the terminating LF when the table ends.
  if (!markup && !tail.includes('\n\n')) {
    const probe = `x\n:-\n${tail}`;
    stats.tableUnits += probe.length;
    if (Lexer.rules.block.gfm.table.exec(probe)?.[3] === tail)
      return continueTable(state, chunk, tail, inline, links);
  }
  const input = state.header + tail;
  const tokens = lex(input);
  const changed = tokens[0];
  if (!isToken(changed, 'table')) return;
  const n = state.header.length;
  // At a blank line Marked gives the terminating newlines to a space
  // token, even when the shortened table contains only the delimiter.
  if (changed.raw.length < n && changed.raw !== state.header.slice(0, -1)) return;
  // Only an interruption needs the sealed prefix. During normal growth
  // the complete token raw already contains that prefix plus pending.
  const sealed = state.token.raw.slice(0, state.token.raw.length - state.pending.length);
  const raw = changed.raw.length < n ? sealed.slice(0, -1) : sealed + changed.raw.slice(n);
  const rows = state.token.rows.slice(0, state.rows);
  // The open row may have gained only a closing pipe or newline.
  const pendingRow = state.token.rows[state.rows];
  if (state.pending && pendingRow && equal(pendingRow, changed.rows[0])) {
    changed.rows[0] = pendingRow;
  }
  for (const row of changed.rows) rows.push(row);
  const token = { ...state.token, raw, rows };
  tokens[0] = token;
  if (tokens.length !== 1 || changed.raw !== input) return { tokens };
  const edge = tail.lastIndexOf('\n') + 1;
  return {
    tokens,
    next: {
      kind: 'table',
      token,
      header: state.header,
      hasLinks: state.hasLinks,
      pending: tail.slice(edge),
      rows: rows.length - Number(edge < tail.length),
    },
  };
}
