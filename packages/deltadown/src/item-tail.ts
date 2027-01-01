import type { Links, Token, Tokens, TokensList } from 'marked';
import { classifyItemInline, extendInline, type OpenInline } from './inline.js';
import { literalLine, literalTail, paragraphs } from './literals.js';
import { detach, hasPrefix, isToken, noLinks, withLinks } from './snapshot.js';
import { literal, simpleSpans } from './spans.js';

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
  if (/\s$/.test(token.raw) || token.raw.includes('<')) return;
  if (endsInProse(token)) return { kind: 'list', token, last: token.raw.slice(-3), spaces: '' };
  if (inherited || /\[[\t\fxX\p{Z}]\][ \t]+\S/u.test(token.raw)) return;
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
    if (tokens.length !== at + 1 || list.raw !== tail) return;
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

// A flush-left sibling starting with a word cannot be a thematic
// break, a task or a continuation. Keep the old line's inline nodes
// and give its terminating LF to the item, never to its text.
const wordItem = /^[-*+] (?:\*\*)?[\p{L}\p{N}]/u;

export function appendSibling(
  state: OpenList,
  chunk: string,
  links: Links,
  lex: (text: string) => TokensList,
  inline: (text: string) => Token[],
): TokensList | undefined {
  if (!state.inline || state.token.loose) return;
  // An unindented literal paragraph after a blank line ends the list.
  if (!state.spaces && chunk.startsWith('\n\n') && !chunk.includes('\n', 2)) {
    const blocks = paragraphs(chunk.slice(2), true);
    if (blocks?.length !== 1) return;
    blocks.unshift(state.token, { type: 'space', raw: '\n\n' });
    return blocks;
  }
  const lf = chunk.indexOf('\n');
  if (lf < 0 || chunk.includes('\n', lf + 1) || /[<\t\r\u2028\u2029[\]\\\x60]/.test(chunk)) return;
  const line = chunk.slice(lf + 1);
  const marker = state.token.raw[0];
  if (!marker) return;
  if (line && (state.token.ordered || !line.startsWith(marker) || !wordItem.test(line))) return;
  if (!line && state.spaces) return;
  const prefix = chunk.slice(0, lf);
  if (/[*_~]/.test(prefix)) return;
  const done = lf ? extendList(state, prefix, links, inline)?.next : state;
  if (!done || done.spaces) return;
  // One terminal LF belongs to list.raw, not to the last item or its text.
  if (!line) return withLinks([{ ...done.token, raw: done.token.raw + '\n' }], links);
  return joinSibling(done.token, done.token.raw + '\n', marker, line, lex);
}

// The replacement already preserves the cut and the list marker. A
// single strong label with only words cannot become a task, a nested
// block or a rule. Rebuild its text job without lexing the list again.
function editLabel(list: Tokens.List, raw: string): TokensList | undefined {
  const item = list.items[0];
  if (!item || item.task || list.loose) return;
  const label = /^((?:[-*+]|\d{1,9}[.)]) )\*\*([\p{L}\p{N}]+(?: [\p{L}\p{N}]+)*)\*\*$/u.exec(raw);
  if (!label?.[1] || !label[2] || !list.raw.startsWith(label[1])) return;
  const text = raw.slice(label[1].length);
  const strong: Tokens.Strong = {
    type: 'strong',
    raw: text,
    text: label[2],
    tokens: [literal(label[2])],
  };
  const block: Tokens.Text = { type: 'text', raw: text, text, tokens: [strong] };
  return withLinks([{ ...list, raw, items: [{ ...item, raw, text, tokens: [block] }] }], noLinks());
}

// A snapshot may change a provisional closer in the final item. A
// matching bullet with a word after it still starts a sibling. Keep
// earlier single-line jobs only if their complete source is unchanged.
export function editSibling(
  list: Tokens.List,
  src: string,
  lex: (text: string) => TokensList,
): TokensList | undefined {
  if (list.items.length === 1) return editLabel(list, src);
  if (list.ordered || list.loose) return;
  const last = list.items.at(-1);
  const marker = list.raw[0];
  if (
    !last ||
    !marker ||
    !list.raw.endsWith(last.raw) ||
    /[<\t\r\u2028\u2029[\]\\\x60]/.test(list.raw)
  )
    return;
  const offset = list.raw.length - last.raw.length;
  if (!offset || list.raw[offset - 1] !== '\n' || src[offset] !== marker) return;
  const line = src.slice(offset);
  if (!wordItem.test(line) || /[<\t\r\n\u2028\u2029[\]\\\x60]/.test(line)) return;
  const prefix = list.raw.slice(0, offset);
  if (!hasPrefix(src, prefix)) return;
  for (const item of list.items) {
    if (
      !item.raw.startsWith(marker) ||
      !wordItem.test(item.raw) ||
      item.text.includes('\n') ||
      item.raw.length !== item.text.length + (item === last ? 2 : 3)
    )
      return;
  }

  const suffix = lex(detach(line));
  const fresh = suffix[0];
  if (!isToken(fresh, 'list') || fresh.ordered || fresh.loose || fresh.items.length !== 1) return;
  suffix[0] = {
    ...list,
    raw: prefix + fresh.raw,
    items: list.items.slice(0, -1).concat(fresh.items),
  };
  return suffix;
}

// A streaming view can withhold the next bullet and leave exactly the
// separator on the preceding list. This LF already belongs to list.raw.
export function afterListBreak(
  list: Tokens.List,
  line: string,
  lex: (text: string) => TokensList,
): TokensList | undefined {
  const marker = list.raw[0];
  if (
    list.ordered ||
    list.loose ||
    !marker ||
    !line.startsWith(marker) ||
    !wordItem.test(line) ||
    /[<\t\r\n\u2028\u2029[\]\\\x60]/.test(line) ||
    !/\S\n$/.test(list.raw) ||
    list.raw.includes('<')
  )
    return;
  return joinSibling(list, list.raw, marker, line, lex);
}

function joinSibling(
  list: Tokens.List,
  prefix: string,
  marker: string,
  line: string,
  lex: (text: string) => TokensList,
): TokensList | undefined {
  const last = list.items.at(-1);
  if (
    !last ||
    !last.raw.startsWith(marker) ||
    !wordItem.test(last.raw) ||
    last.raw.slice(2) !== last.text ||
    /[\n\r\t\x60\\]/.test(last.text)
  )
    return;

  const suffix = lex(detach(line));
  const fresh = suffix[0];
  if (!isToken(fresh, 'list') || fresh.ordered || fresh.loose || fresh.items.length !== 1) return;
  const item = fresh.items[0];
  if (!item || item.task) return;
  const items = list.items.slice();
  items[items.length - 1] = { ...last, raw: last.raw + '\n' };
  items.push(item);
  suffix[0] = { ...list, items, raw: prefix + fresh.raw };
  return suffix;
}

export function listSnapshot<T extends { token: Tokens.List; spaces: string }>(
  next: T,
  links: Links,
) {
  const { token, spaces } = next;
  // The tokenizer trims the final item. Lexer.blockTokens then turns
  // one trailing space into the end of the list or emits a space token.
  // Preserve the real spaces for the next write, even across snapshots.
  const block = spaces.length === 1 ? { ...token, raw: token.raw + spaces } : token;
  const tokens = withLinks([block], links);
  if (spaces.length > 1) tokens.push({ type: 'space', raw: spaces });
  return { tokens, next };
}
