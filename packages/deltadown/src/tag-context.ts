import type { Token, Tokens } from 'marked';
import { isToken } from './snapshot.js';
import { isOpenTag } from './tags.js';

// Table alignment pads short rows and truncates long ones. Only a real,
// unterminated cell at the physical end of the row can still receive input.
const lastCells = new WeakMap<Tokens.Table, Token[] | undefined>();

const content = /[^ \t]/;

function lastCell(table: Tokens.Table) {
  const row = table.raw.slice(table.raw.lastIndexOf('\n') + 1);
  let start = 0;
  let column = 0;
  for (let i = row.indexOf('|'); i >= 0; i = row.indexOf('|', i + 1)) {
    let j = i;
    while (j > start && row[j - 1] === '\\') j--;
    if ((i - j) % 2) continue;
    if (start || content.test(row.slice(0, i))) column++;
    start = i + 1;
  }
  if (!content.test(row.slice(start))) return;
  return table.rows.at(-1)?.[column]?.tokens;
}

export function recordMaskedCell(table: Tokens.Table) {
  lastCells.set(table, lastCell(table));
}

// List and quote parsing can remove physical line endings. Keep that
// information from the root, before Marked strips container prefixes.
export function trailingBreaks(src: string) {
  let breaks = 0;
  for (let i = src.length - 1; i >= 0; i--) {
    if (src[i] === '\n') {
      if (++breaks === 2) break;
    } else if (!/\s/.test(src.charAt(i))) break;
  }
  return breaks;
}

// One place to decide whether incomplete markup can still be completed.
// Compare array identity, not text or queue order. Marked can enqueue jobs
// not ultimately retained in the visible tree.
export function openLeaf(nodes: Token[], breaks: number): Token[] | undefined {
  if (breaks >= 2) return;
  for (;;) {
    const last = nodes.at(-1);
    if (isToken(last, 'space') && /\n[^\n]*\n/.test(last.raw)) return;
    const block = isToken(last, 'space') ? nodes.at(-2) : last;
    if (isToken(block, 'list')) nodes = block.items.at(-1)?.tokens ?? [];
    else if (isToken(block, 'blockquote')) {
      if (breaks && /\n[ \t]*>[ \t]*\n?$/.test(block.raw)) return;
      breaks = Math.max(breaks, trailingBreaks(block.text));
      if (breaks >= 2) return;
      nodes = block.tokens;
    } else {
      if (isToken(block, 'paragraph') || isToken(block, 'text')) return block.tokens;
      if (breaks) return;
      if (isToken(block, 'heading') && !block.raw.includes('\n')) return block.tokens;
      if (isToken(block, 'table') && !block.raw.endsWith('\n') && block.rows.length)
        return lastCells.has(block) ? lastCells.get(block) : lastCell(block);
      return;
    }
  }
}

/** Whether the last visible block ends in a tag that a later write can complete. */
export function endsInOpenTag(blocks: Token[]): boolean {
  const last = blocks.at(-1);
  const block = isToken(last, 'space') ? blocks.at(-2) : last;
  if (isToken(block, 'list')) return endsInOpenTag(block.items.at(-1)?.tokens ?? []);
  if (isToken(block, 'blockquote')) return endsInOpenTag(block.tokens);
  // An open tag reaches the end of the input, whichever column it is in.
  if (isToken(block, 'table'))
    return !!block.rows.at(-1)?.some((cell) => isOpenTag(cell.tokens.at(-1)));
  return !!block && 'tokens' in block && isOpenTag(block.tokens?.at(-1));
}
