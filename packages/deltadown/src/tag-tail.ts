import type { Token } from 'marked';
import { isToken } from './snapshot.js';
import { isOpenTag } from './tags.js';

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
