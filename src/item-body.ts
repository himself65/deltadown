import type { Links, Tokens, TokensList } from 'marked';
import { listSnapshot } from './item-tail.js';
import { classifyLiteral, extendLiteral, type OpenLiteral } from './literals.js';
import { isToken } from './snapshot.js';

type Fence = Extract<OpenLiteral, { kind: 'fence' }>;

export interface OpenItemBody {
  kind: 'item-body';
  token: Tokens.List;
  indent: string;
  spaces: string;
  fence?: Fence;
}

// Every possible list interrupter in Marked starts to the left of the
// content column. Avoid lazy lines and tab expansion. Blank lines can
// be shorter, but excess spaces survive inside a fenced code block.
function project(raw: string, indent: string): string | undefined {
  const lines = raw.split('\n');
  for (let i = 1; i < lines.length; i++) {
    const line = lines[i];
    if (line === undefined || (!line.startsWith(indent) && /[^ ]/.test(line))) return;
    lines[i] = line.slice(indent.length);
  }
  return lines.join('\n');
}

const marker = /^ {0,3}(?:[-*+]|\d{1,9}[.)]) {1,4}(?=\S)/;
const unsupportedSpace = /[^\S \n]/;
const inlineContext = /[<[]/;

export function classifyItemBody(token: Tokens.List): OpenItemBody | undefined {
  const item = token.items.at(-1);
  const last = item?.tokens.at(-1);
  if (!item || item.task || !last || !item.raw.includes('\n') || !token.raw.endsWith(item.raw))
    return;
  let fence: Fence | undefined;
  if (isToken(last, 'code')) {
    const literal = classifyLiteral(last);
    if (literal?.kind !== 'fence') return;
    fence = literal;
  } else if (
    !token.loose ||
    !isToken(last, 'paragraph') ||
    item.tokens.at(-2)?.type !== 'space' ||
    !/^\p{L}/u.test(last.raw) ||
    inlineContext.test(token.raw) ||
    !item.tokens.every((t) => t.type === 'paragraph' || t.type === 'space')
  )
    return;
  const width = marker.exec(item.raw)?.[0].length;
  if (!width || unsupportedSpace.test(item.raw) || !item.text.endsWith(last.raw)) return;
  const indent = ' '.repeat(width);
  if (project(item.raw.slice(width), indent) !== item.text) return;
  return { kind: 'item-body', token, indent, spaces: '', fence };
}

export function extendItemBody(
  state: OpenItemBody,
  chunk: string,
  links: Links,
  lex: (src: string, top: boolean) => TokensList,
) {
  if (unsupportedSpace.test(chunk)) return;
  // The outer lexer owns the entire trailing gap until a non-space
  // arrives. Dedenting the gap any earlier loses the real indentation.
  const delta = state.spaces + chunk;
  const raw = delta.trimEnd();
  const spaces = delta.slice(raw.length);
  if (!raw) return listSnapshot({ ...state, spaces }, links);
  const text = project(raw, state.indent);
  if (!text) return;

  const item = state.token.items.at(-1);
  const last = item?.tokens.at(-1);
  if (!item || !last) return;
  const tokens = item.tokens.slice(0, -1);
  let fence = state.fence;
  if (fence) {
    const next = extendLiteral(fence, text);
    if (next?.kind !== 'fence') return;
    fence = next;
    tokens.push(next.token);
  } else {
    // No list, quote or inline state crosses this blank line. Read
    // only the last paragraph in Marked's non-top-level mode and
    // perform the same final text promotion as a known loose list.
    if (inlineContext.test(text)) return;
    const suffix = lex(last.raw + text, false);
    for (const child of suffix) {
      if (child.type === 'text') child.type = 'paragraph';
      else if (child.type !== 'space') return;
      tokens.push(child);
    }
    if (!/^\p{L}/u.test(tokens.at(-1)?.raw ?? '')) return;
  }
  const items = state.token.items.slice();
  items[items.length - 1] = { ...item, raw: item.raw + raw, text: item.text + text, tokens };
  const token = { ...state.token, raw: state.token.raw + raw, items };
  return listSnapshot({ ...state, token, spaces, fence }, links);
}
