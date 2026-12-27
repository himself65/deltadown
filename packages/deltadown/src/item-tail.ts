import type { Links, Token, Tokens, TokensList } from 'marked';
import { classifyItemInline, extendInline, type OpenInline } from './inline.js';
import { literalLine, literalTail } from './literals.js';
import { isToken, withLinks } from './snapshot.js';
import { simpleSpans } from './spans.js';

export interface OpenList {
  kind: 'list';
  token: Tokens.List;
  last: string;
  spaces: string;
  inline?: OpenInline;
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
function appendToList(list: Tokens.List, chunk: string, inline?: OpenInline): Tokens.List {
  const items = list.items.slice();
  const item = items.at(-1);
  const block = item?.tokens.at(-1);
  if (!item || !block) throw new Error('Expected an open list item');
  const text = item.text + chunk;
  const last = { ...item, raw: item.raw + chunk, text };
  if (isToken(block, 'list')) {
    last.tokens = item.tokens.slice();
    last.tokens[last.tokens.length - 1] = appendToList(block, chunk);
  } else if (inline) {
    last.tokens = [{ ...block, raw: text, text, tokens: inline.token.tokens }];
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

// A non-task item with one unchanged physical line has the same
// inline job in tight and loose lists. Its outer block type differs.
function richTail(list: Tokens.List, cjk?: boolean): OpenInline | undefined {
  const item = list.items.at(-1);
  if (!item || item.task || item.tokens.length !== 1 || !item.raw.endsWith(item.text)) return;
  const block = item.tokens[0];
  if (
    !(isToken(block, 'text') || isToken(block, 'paragraph')) ||
    block.raw !== item.text ||
    block.text !== item.text ||
    !block.tokens
  )
    return;
  if (!/^ {0,3}(?:[-*+]|\d{1,9}[.)]) +$/.test(item.raw.slice(0, -item.text.length))) return;
  return classifyItemInline(item.text, block.tokens, cjk);
}

export function classifyList(
  token: Tokens.List,
  inherited: boolean,
  cjk?: boolean,
): OpenList | undefined {
  if (token.raw.endsWith('\n') || token.raw.includes('<')) return;
  if (endsInProse(token)) return { kind: 'list', token, last: token.raw.slice(-3), spaces: '' };
  if (inherited || /\[[xX ]\] +\S/.test(token.raw)) return;
  const inline = richTail(token, cjk);
  if (inline) return { kind: 'list', token, last: '', spaces: '', inline };
  return;
}

// A first chunk or a new sibling may end with a space before we have a
// cursor. Undo only the two exact display forms produced by listSnapshot.
// Never treat a real line break or another block as pending spaces.
export function spacedList(
  tokens: TokensList,
  at: number,
  tail: string,
  cjk?: boolean,
): OpenList | undefined {
  const list = tokens[at];
  if (!isToken(list, 'list') || !tail.endsWith(' ')) return;
  const raw = tail.trimEnd();
  const spaces = tail.slice(raw.length);
  if (!/^ +$/.test(spaces) || !list.items.at(-1)?.text.startsWith('**')) return;
  if (spaces.length === 1) {
    if (tokens.length !== at + 1 || list.raw !== `${raw}\n`) return;
  } else {
    const spacer = tokens[at + 1];
    if (
      tokens.length !== at + 2 ||
      !isToken(spacer, 'space') ||
      spacer.raw !== spaces ||
      list.raw !== raw
    )
      return;
  }
  const open = classifyList({ ...list, raw }, false, cjk);
  if (open?.inline) return { ...open, spaces };
  return;
}

export function extendList(
  state: OpenList,
  chunk: string,
  links: Links,
  lexInline: (text: string) => Token[],
) {
  let { last, inline } = state;
  if (inline) {
    if (/<|[^\S ]/.test(chunk)) return;
  } else {
    const nextLast = literalTail(last, chunk);
    if (nextLast === undefined) return;
    last = nextLast;
  }
  const delta = state.spaces + chunk;
  const body = delta.trimEnd();
  const spaces = delta.slice(body.length);
  if (inline && body) {
    if (!inline.index && !inline.head) {
      // No spans to keep yet. Retry just this inline job until its first
      // cut is safe, then resume from that cut on subsequent writes.
      const text = inline.pending + body;
      inline = classifyItemInline(text, simpleSpans(text) ?? lexInline(text), inline.cjk);
    } else {
      inline = extendInline(inline, body, lexInline);
    }
    if (!inline) return;
  }
  const token = body ? appendToList(state.token, body, inline) : state.token;
  const next: OpenList = { kind: 'list', token, last, spaces, inline };
  return listSnapshot(next, links);
}

export function listSnapshot<T extends { token: Tokens.List; spaces: string }>(
  next: T,
  links: Links,
) {
  const { token, spaces } = next;
  // The tokenizer trims the final item. Lexer.blockTokens then turns
  // one trailing space into a newline or emits a separate space token.
  // Preserve the real spaces for the next write, even across snapshots.
  const block = spaces.length === 1 ? { ...token, raw: `${token.raw}\n` } : token;
  const tokens = withLinks([block], links);
  if (spaces.length > 1) tokens.push({ type: 'space', raw: spaces });
  return { tokens, next };
}
