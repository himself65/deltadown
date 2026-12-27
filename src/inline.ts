import type { Token, Tokens } from 'marked';
import type { OpenLiteral } from './literals.js';
import { isToken } from './snapshot.js';
import { simpleSpans, strongLabel } from './spans.js';

export interface OpenInline {
  kind: 'inline';
  token: Tokens.Paragraph;
  /** First unsettled token, paired with the source still needed for it. */
  index: number;
  pending: string;
}

// Advance only over already-tokenized spans. A single line starting with
// a letter or a closed strong label stays a paragraph. The caller excludes inherited definitions.
const opener = /[\\`[*_~<]/;

function prose(raw: string): boolean {
  if (!opener.test(raw)) return true;
  // Without definitions a simple bracketed word followed by a space is
  // literal. An unmatched bracket or a possible destination stays live.
  return raw.includes('[') && !opener.test(raw.replace(/\[[\p{L}\p{N} -]+\] /gu, ' '));
}

function selfContained(token: Token): boolean {
  if (isToken(token, 'em') || isToken(token, 'strong') || isToken(token, 'del')) {
    // A single paired run, possibly nested emphasis using the same marker.
    return (
      !opener.test(token.text) ||
      (token.type === 'em' &&
        token.tokens.length === 1 &&
        isToken(token.tokens[0], 'strong') &&
        token.raw[0] === token.text[0] &&
        token.tokens[0].raw === token.text &&
        !opener.test(token.tokens[0].text))
    );
  }
  if (isToken(token, 'codespan') || isToken(token, 'escape')) {
    // Marked masks a complete code span (including nested shorter ticks)
    // and escaped punctuation before matching emphasis.
    return true;
  }
  if (isToken(token, 'html')) {
    // Never commit an anchor or raw-text opener. The following inline
    // run must start with the same state as a new stock lexer.
    return (
      'inLink' in token &&
      !token.inLink &&
      !token.inRawBlock &&
      /^<\/?[a-zA-Z][a-zA-Z0-9-]*>$/.test(token.raw)
    );
  }
  if (isToken(token, 'link') || isToken(token, 'image')) {
    if (token.type === 'link' && token.autolink) {
      // With whitespace already present the URL/email cannot grow. Do
      // not allow openers of code, link or HTML masks in the URL.
      return !opener.test(token.raw);
    }
    // Require a simple label and literal destination, optionally one
    // level of balanced parentheses and an unescaped quoted title.
    const prefix = token.type === 'image' ? '!' : '';
    const title = token.title ? ` "${token.title}"` : '';
    return (
      !/[[\]\\`<]/.test(token.text) &&
      !/[\s()[\]\\`<>]/.test(token.href.replace(/\([^()]*\)/g, '')) &&
      !/[[\]\\`<>]/.test(token.href) &&
      !/[()[\]\\`<>"]/.test(token.title || '') &&
      token.raw === `${prefix}[${token.text}](${token.href}${title})`
    );
  }
  return false;
}

// Only cut after a non-text token. Keep a space (optionally preceded by
// punctuation) in the suffix. This preserves delimiter flanking, prevents
// email/URL growth and avoids merging with an earlier text token.
function advance(token: Tokens.Paragraph, index: number, pending: string): OpenInline | undefined {
  const { tokens } = token;
  let offset = 0;
  let cut = 0;
  for (let i = index; i + 1 < tokens.length; i++) {
    const span = tokens[i];
    const next = tokens[i + 1];
    if (!span || !next) break;
    offset += span.raw.length;
    if (span.type === 'text') {
      if (!prose(span.raw)) break;
      continue;
    }
    if (!selfContained(span)) break;
    if (/^[.,!?;:]? /.test(next.raw)) {
      index = i + 1;
      cut = offset;
    } else if (span.type !== 'html') {
      break;
    }
  }
  if (!index) return;
  return { kind: 'inline', token, index, pending: pending.slice(cut) };
}

export function classifyInline(token: Token): OpenInline | undefined {
  if (
    !isToken(token, 'paragraph') ||
    token.tokens.length < 2 ||
    !(token.raw[0] === '*'
      ? strongLabel.test(token.raw)
      : token.tokens.length >= 3 && /^\p{L}/u.test(token.raw)) ||
    /[\r\n]/.test(token.raw)
  )
    return;
  return advance(token, 0, token.raw);
}

// List grammar has already selected a single text job. A completed
// leading link or code span also establishes a stable item opener.
export function classifyItemInline(text: string, tokens: Token[]): OpenInline | undefined {
  if (tokens.length < 2 || /[\r\n\u2028\u2029]/.test(text)) return;
  const first = tokens[0];
  if (
    !/^\p{L}/u.test(text) &&
    !strongLabel.test(text) &&
    !isToken(first, 'link') &&
    !isToken(first, 'image') &&
    !(isToken(first, 'codespan') && !text.startsWith('```'))
  )
    return;
  return advance({ type: 'paragraph', raw: text, text, tokens }, 0, text);
}

export function extendInline(
  state: OpenInline,
  chunk: string,
  lexInline: (source: string) => Token[],
): OpenInline | undefined {
  if (/[\r\n]/.test(chunk)) return;
  const pending = state.pending + chunk;
  const tail = simpleSpans(pending) ?? lexInline(pending);
  const raw = state.token.raw + chunk;
  const tokens = state.token.tokens.slice(0, state.index).concat(tail);
  return advance({ ...state.token, raw, text: raw, tokens }, state.index, pending);
}

// An admitted single line stays a paragraph before an exact blank
// line. Indentation and another LF can change ownership of the gap.
// Inline HTML can carry anchor state into the following block.
export function closeParagraph(
  state: OpenInline | Extract<OpenLiteral, { kind: 'plain' }>,
  chunk: string,
  lf: number,
  lexInline: (source: string) => Token[],
): Tokens.Paragraph | undefined {
  if (chunk[lf + 1] !== '\n' || lf + 2 >= chunk.length || /\s/.test(chunk.charAt(lf + 2))) return;
  const delta = chunk.slice(0, lf);
  const raw = state.token.raw + delta;
  if (raw.includes('<')) return;
  if (!delta) return state.token;
  const pending = state.kind === 'inline' ? state.pending + delta : raw;
  // After a committed span pending begins with a delimiter and a space,
  // or just a space. Unsupported spans need the full pending inline pass.
  const suffix = simpleSpans(pending) ?? lexInline(pending);
  const tokens =
    state.kind === 'inline' ? state.token.tokens.slice(0, state.index).concat(suffix) : suffix;
  return { type: 'paragraph', raw, text: raw, tokens };
}
