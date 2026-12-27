import type { Token, Tokens, TokensList } from 'marked';
import { isToken, withLinks } from './snapshot.js';

export type OpenLiteral =
  | { kind: 'heading'; token: Tokens.Heading; last: string; spaces: string }
  | { kind: 'plain'; token: Tokens.Paragraph; last: string }
  | {
      kind: 'html';
      token: Tokens.HTML;
      close: RegExp;
      lookbehind: string;
      width: number;
      blank: boolean;
    }
  | {
      kind: 'fence';
      token: Tokens.Code;
      identity: { labelsClosed?: boolean };
      delimiter: string;
      run: number;
      afterLF: boolean;
    };

const specials = /[^\p{L}\p{M}\p{N} .,，。！?？、：；’'“”()%–—-]/u;

export function literalLine(text: string): boolean {
  return /^\p{L}/u.test(text) && !specials.test(text) && !/www\./i.test(text);
}

// Stock GFM has only one possible interpretation of these runs of single
// literal lines. Every separator must be an exact pair of newlines. A
// partial delimiter, indent, reference, URL or markup returns to Marked.
export function paragraphs(src: string, afterGap: boolean): TokensList | undefined {
  // Reject common markup before allocating parts. This cheap negative
  // filter is a subset of specials. Each part still needs literalLine.
  if ((!afterGap && !src.includes('\n\n')) || /[\\`*_[~<@:&|#>]/.test(src) || !/^\p{L}/u.test(src))
    return;
  // A verified gap before src also qualifies a single final line.
  const parts = src.split('\n\n');
  const tokens: Token[] = [];
  for (let i = 0; i < parts.length; i++) {
    const text = parts[i];
    if (text === undefined) return;
    if (i) tokens.push({ type: 'space', raw: '\n\n' });
    if (!text && i === parts.length - 1) break;
    if (!literalLine(text)) return;
    tokens.push({
      type: 'paragraph',
      raw: text,
      text,
      tokens: [{ type: 'text', raw: text, text, escaped: false }],
    });
  }
  return withLinks(tokens, Object.create(null));
}

// One unmatched run remains literal while the appended text contains
// no closer or other GFM syntax. Brackets are excluded because a later
// parenthesis could finish a destination.
const unfinished = /^\p{L}[\p{L}\p{N} ]* (?:\*\*?|~~|\x60)[\p{L}\p{N} ]*$/u;

function trailingRun(text: string, marker: string): number {
  let i = text.length;
  while (i && text[i - 1] === marker) i--;
  return text.length - i;
}

export function classifyLiteral(token: Token): OpenLiteral | undefined {
  if (isToken(token, 'paragraph') && token.tokens.length === 1) {
    const first = token.tokens[0];
    if (
      isToken(first, 'text') &&
      first.text === token.raw &&
      (literalLine(token.raw) || unfinished.test(token.raw))
    ) {
      return { kind: 'plain', token, last: token.raw.slice(-3) };
    }
  }
  if (
    isToken(token, 'heading') &&
    token.raw.startsWith('#') &&
    token.raw.endsWith(token.text) &&
    token.tokens.length === 1 &&
    literalLine(token.text)
  ) {
    return { kind: 'heading', token, last: token.raw.slice(-3), spaces: '' };
  }
  if (isToken(token, 'html') && 'pre' in token) {
    // Type 1 HTML ends at the first matching end tag. Other HTML blocks
    // can be interrupted by a blank line, or by different terminators.
    const tag = /^ {0,3}<(script|pre|style|textarea)[\s>]/i.exec(token.raw)?.[1];
    if (tag) {
      const close = new RegExp(`</${tag}>`, 'i');
      if (close.test(token.raw)) return;
      const width = tag.length + 2;
      return {
        kind: 'html',
        token,
        close,
        width,
        lookbehind: token.raw.slice(-width),
        blank: /\n[ \t]*$/.test(token.raw),
      };
    }
  }
  if (isToken(token, 'code')) {
    const delimiter = /^(?:~{3,}|\x60{3,})/.exec(token.raw)?.[0];
    if (!delimiter) return;
    const body = token.raw.indexOf('\n') + 1;
    if (!body) return;
    // In a column-zero open fence Marked removes only the final body LF.
    // A closed token necessarily lost at least the closing delimiter.
    const afterLF = token.raw.length > body && token.raw.endsWith('\n');
    if (token.text.length !== token.raw.length - body - Number(afterLF)) return;
    const run = trailingRun(token.raw, delimiter.charAt(0));
    if (run >= delimiter.length) return;
    return { kind: 'fence', identity: {}, token, delimiter, run, afterLF };
  }
  return;
}

// A bare GFM URL can begin up to three characters before this write.
export function literalTail(last: string, chunk: string): string | undefined {
  if (specials.test(chunk) || (chunk.includes('.') && /www\./i.test(last + chunk))) return;
  return chunk.length >= 3 ? chunk.slice(-3) : (last + chunk).slice(-3);
}

export function extendLiteral(state: OpenLiteral, chunk: string): OpenLiteral | undefined {
  if (state.kind === 'plain') {
    const last = literalTail(state.last, chunk);
    if (last === undefined) return;
    const raw = state.token.raw + chunk;
    const first = state.token.tokens[0];
    if (!first) return;
    const text = { ...first, raw, text: raw };
    const token = { ...state.token, raw, text: raw, tokens: [text] };
    return {
      kind: 'plain',
      token,
      last,
    };
  }
  const raw = state.token.raw + chunk;
  if (state.kind === 'heading') {
    const last = literalTail(state.last, chunk);
    if (last === undefined) return;
    // Outer raw owns every space. The visible title does not gain the
    // pending spaces until another literal word follows.
    const body = chunk.trimEnd();
    if (!body)
      return { ...state, last, spaces: state.spaces + chunk, token: { ...state.token, raw } };
    const text = state.token.text + state.spaces + body;
    const token: Tokens.Heading = {
      ...state.token,
      raw,
      text,
      tokens: [{ type: 'text', raw: text, text, escaped: false }],
    };
    return { kind: 'heading', last, spaces: chunk.slice(body.length), token };
  }
  if (state.kind === 'html') {
    const joined = state.lookbehind + chunk;
    // Marked can split two trailing blank lines into a separate space
    // token. A single blank line can straddle an arbitrary number of writes.
    const lines = state.blank ? `\n${chunk}` : chunk;
    if (state.close.test(joined) || /\n[ \t]*\n[ \t]*$/.test(lines)) return;
    return {
      ...state,
      token: { ...state.token, raw, text: raw },
      lookbehind: joined.slice(-state.width),
      blank: /\n[ \t]*$/.test(lines),
    };
  }
  // A closer needs the entire opening run, even if it is split over
  // several writes. A shorter run in a template literal is ordinary code.
  const { delimiter } = state;
  let run = 0;
  const marker = delimiter.charAt(0);
  if (chunk.includes(marker)) {
    if (chunk.includes(delimiter) || (state.run && chunk.startsWith(delimiter.slice(state.run))))
      return;
    run = trailingRun(chunk, marker);
    if (run === chunk.length) run += state.run;
  }
  // Marked removes exactly one trailing newline from an open code block.
  const afterLF = chunk.endsWith('\n');
  const text =
    state.token.text + (state.afterLF ? '\n' : '') + (afterLF ? chunk.slice(0, -1) : chunk);
  return { ...state, token: { ...state.token, raw, text }, run, afterLF };
}
