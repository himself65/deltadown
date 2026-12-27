import type { Links, Tokens, TokensList } from 'marked';
import { literalLine, literalTail } from './literals.js';
import { isToken, withLinks } from './snapshot.js';

export interface OpenList {
  kind: 'list';
  token: Tokens.List;
  last: string;
  spaces: string;
}

const startsItem = /^ {0,3}(?:[-*+]|\d{1,9}[.)]) +\p{L}/u;

// A tight list can end in a literal item several levels down. Its body
// must be one physical line, with no checkbox or lazy continuation.
function endsInProse(list: Tokens.List): boolean {
  const item = list.items.at(-1);
  const block = item?.tokens.at(-1);
  if (!item || list.loose || item.task) return false;
  if (isToken(block, 'list')) return endsInProse(block);
  if (!isToken(block, 'text') || item.tokens.length !== 1 || block.tokens?.length !== 1)
    return false;
  const text = block.tokens[0];
  return (
    isToken(text, 'text') &&
    text.raw === item.text &&
    text.text === item.text &&
    item.raw.endsWith(item.text) &&
    startsItem.test(item.raw) &&
    literalLine(item.text)
  );
}

// Copy just the ancestor path. All the other items, including their
// token arrays, belong to previous immutable snapshots.
function appendToList(list: Tokens.List, chunk: string): Tokens.List {
  const items = list.items.slice();
  const item = items.at(-1);
  const block = item?.tokens.at(-1);
  if (!item || !block) throw new Error('Expected an open list item');
  const text = item.text + chunk;
  const last = { ...item, raw: item.raw + chunk, text };
  if (isToken(block, 'list')) {
    last.tokens = item.tokens.slice();
    last.tokens[last.tokens.length - 1] = appendToList(block, chunk);
  } else {
    last.tokens = [
      {
        type: 'text',
        raw: text,
        text,
        tokens: [{ type: 'text', raw: text, text, escaped: false }],
      },
    ];
  }
  items[items.length - 1] = last;
  return { ...list, raw: list.raw + chunk, items };
}

export function classifyList(token: Tokens.List): OpenList | undefined {
  if (token.raw.endsWith('\n') || token.raw.includes('<') || !endsInProse(token)) return;
  return { kind: 'list', token, last: token.raw.slice(-3), spaces: '' };
}

export function extendList(state: OpenList, chunk: string, links: Links) {
  const last = literalTail(state.last, chunk);
  if (last === undefined) return;
  const delta = state.spaces + chunk;
  const body = delta.trimEnd();
  const spaces = delta.slice(body.length);
  const token = body ? appendToList(state.token, body) : state.token;
  const next: OpenList = { kind: 'list', token, last, spaces };
  // The tokenizer trims the final item. Lexer.blockTokens then turns
  // one trailing space into a newline or emits a separate space token.
  // Preserve the real spaces for the next write, even across snapshots.
  const block = spaces.length === 1 ? { ...token, raw: `${token.raw}\n` } : token;
  const tokens = withLinks([block], links);
  if (spaces.length > 1) tokens.push({ type: 'space', raw: spaces });
  return { tokens, next };
}

// A sibling with a confirmed bullet and a letter cannot turn into a
// thematic break or be absorbed into the preceding item. Start Marked
// there, including any trailing whitespace from the original source.
// Keep tasks and inline HTML together because their parsing can depend
// on the queue or inline state from earlier items.
export function resumeList(
  list: Tokens.List,
  src: string,
  lex: (text: string) => TokensList,
): TokensList | undefined {
  if (list.loose || list.items.length < 2 || src.includes('[') || src.includes('<')) return;
  let offset = list.raw.trimEnd().length;
  for (let i = list.items.length - 1; i > 0; i--) {
    const item = list.items[i];
    if (!item) return;
    offset -= item.raw.length;
    if (!startsItem.test(item.raw)) continue;
    if (offset <= 0 || src[offset - 1] !== '\n' || !src.startsWith(item.raw, offset)) return;
    const suffix = lex(src.slice(offset));
    const fresh = suffix[0];
    // A blank line can convert every earlier item to a paragraph.
    if (!isToken(fresh, 'list') || fresh.loose || fresh.ordered !== list.ordered) return;
    suffix[0] = {
      ...fresh,
      start: list.start,
      raw: src.slice(0, offset) + fresh.raw,
      items: list.items.slice(0, i).concat(fresh.items),
    };
    return suffix;
  }
  return;
}
