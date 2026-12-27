import type { Token, Tokens, TokensList } from 'marked';
import { isToken, withLinks } from './snapshot.js';

export type OpenLiteral =
  | { kind: 'plain'; token: Tokens.Paragraph; last: string }
  | { kind: 'fence'; token: Tokens.Code; marker: string; afterLF: boolean };

const specials = /[^\p{L}\p{M}\p{N} .,，。！?？、：；’'“”()%–—-]/u;

function literalLine(text: string): boolean {
  return /^\p{L}/u.test(text) && !specials.test(text) && !/www\./i.test(text);
}

// Stock GFM has only one possible interpretation of these runs of single
// literal lines. Every separator must be an exact pair of newlines. A
// partial delimiter, indent, reference, URL or markup returns to Marked.
export function paragraphs(src: string): TokensList | undefined {
  if (!src.includes('\n\n') || !/^\p{L}/u.test(src)) return;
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

export function classifyLiteral(token: Token): OpenLiteral | undefined {
  if (isToken(token, 'paragraph') && token.tokens.length === 1) {
    const first = token.tokens[0];
    if (isToken(first, 'text') && first.text === token.raw && literalLine(token.raw)) {
      return { kind: 'plain', token, last: token.raw.slice(-3) };
    }
  }
  if (isToken(token, 'code') && /^(?:~{3,}|\x60{3,})/.test(token.raw)) {
    const body = token.raw.indexOf('\n') + 1;
    const marker = token.raw.charAt(0);
    if (body && !token.raw.includes(marker, body)) {
      return {
        kind: 'fence',
        token,
        marker,
        afterLF: token.raw.length > body && token.raw.endsWith('\n'),
      };
    }
  }
  return undefined;
}

export function extendLiteral(state: OpenLiteral, chunk: string): OpenLiteral | undefined {
  const raw = state.token.raw + chunk;
  if (state.kind === 'plain') {
    // A bare GFM URL can begin up to three characters before this write.
    const joined = state.last + chunk;
    if (specials.test(chunk) || /www\./i.test(joined)) return;
    const first = state.token.tokens[0];
    if (!first) return;
    const text = { ...first, raw, text: raw };
    const token = { ...state.token, raw, text: raw, tokens: [text] };
    return { kind: 'plain', token, last: joined.slice(-3) };
  }
  if (chunk.includes(state.marker)) return;
  // Marked removes exactly one trailing newline from an open code block.
  const afterLF = chunk.endsWith('\n');
  const text =
    state.token.text + (state.afterLF ? '\n' : '') + (afterLF ? chunk.slice(0, -1) : chunk);
  return { kind: 'fence', token: { ...state.token, raw, text }, marker: state.marker, afterLF };
}
