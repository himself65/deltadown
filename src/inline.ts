import type { Token, Tokens } from 'marked';
import { isToken } from './snapshot.js';

export interface OpenInline {
  kind: 'inline';
  token: Tokens.Paragraph;
  /** First unsettled token, paired with the source still needed for it. */
  index: number;
  pending: string;
}

// A single line starting with a letter stays a paragraph until a newline.
// The caller excludes HTML and definitions, so there's no inherited link
// context. Only Marked recognizes syntax. These guards reject tokens which
// could still change, or whose masking might reach into a later write.
const opener = /[\\`[*_~]/;

function selfContained(token: Token): boolean {
  if (isToken(token, 'em') || isToken(token, 'strong') || isToken(token, 'del')) {
    // No inner delimiter runs, unmatched brackets, escapes or code masks.
    return !opener.test(token.text);
  }
  if (isToken(token, 'codespan')) {
    return !token.text.includes('`');
  }
  if (isToken(token, 'link') || isToken(token, 'image')) {
    // A simple label and destination, with no title, nested brackets or
    // escapes. In particular, don't commit a GFM email or bare URL.
    const prefix = token.type === 'image' ? '!' : '';
    return (
      !(token.type === 'link' && token.autolink) &&
      !/[[\]\\`]/.test(token.text) &&
      !/[\s()[\]\\`]/.test(token.href) &&
      token.raw === `${prefix}[${token.text}](${token.href})`
    );
  }
  return false;
}

// Advance only over pairs of literal prose and a closed non-text token.
// Keep the following space in the suffix. This preserves delimiter flanking,
// prevents an email/URL crossing the cut and avoids a merge with old text.
// A dangling opener anywhere stops advancement, even if Marked currently
// labels it text. A future closer might swallow every token after it.
function advance(token: Tokens.Paragraph, index: number, pending: string): OpenInline | undefined {
  const { tokens } = token;
  let offset = 0;
  while (index + 2 < tokens.length) {
    const text = tokens[index];
    const span = tokens[index + 1];
    if (
      !isToken(text, 'text') ||
      !text.raw.endsWith(' ') ||
      opener.test(text.raw) ||
      !tokens[index + 2]?.raw.startsWith(' ') ||
      !span ||
      !selfContained(span)
    )
      break;
    offset += text.raw.length + span.raw.length;
    index += 2;
  }
  if (!index) return;
  return { kind: 'inline', token, index, pending: pending.slice(offset) };
}

export function classifyInline(token: Token): OpenInline | undefined {
  if (
    !isToken(token, 'paragraph') ||
    token.tokens.length < 3 ||
    !/^\p{L}/u.test(token.raw) ||
    /[\r\n<]/.test(token.raw)
  )
    return;
  return advance(token, 0, token.raw);
}

export function extendInline(
  state: OpenInline,
  chunk: string,
  lexInline: (source: string) => Token[],
): OpenInline | undefined {
  if (/[\r\n<]/.test(chunk)) return;
  const pending = state.pending + chunk;
  const tail = lexInline(pending);
  const raw = state.token.raw + chunk;
  const tokens = state.token.tokens.slice(0, state.index).concat(tail);
  return advance({ ...state.token, raw, text: raw, tokens }, state.index, pending);
}
