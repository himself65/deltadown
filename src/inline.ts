import type { Token, Tokens } from 'marked';
import { literalTail, type OpenLiteral } from './literals.js';
import { isToken } from './snapshot.js';
import { plainSpans, simpleSpans, strongLabel } from './spans.js';

export interface OpenInline {
  kind: 'inline';
  token: Tokens.Paragraph;
  /** First unsettled token, paired with the source still needed for it. */
  index: number;
  pending: string;
  /** The final LF, if present, belongs to raw only. */
  lines?: boolean;
  /** Last three literal units for detecting a split bare URL. */
  proseTail?: string;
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

// A CJK letter fixes the right flank of a complete span without
// starting an ASCII email address or URL. Keep that letter live.
// Exclude the Yijing symbols between the two ideograph ranges.
const cjkStart = /^[\u3041-\u3096\u30a1-\u30fa\u3400-\u4dbf\u4e00-\u9fff\uac00-\ud7a3]/;

// Cut only after a non-text token, keeping the flanking character
// in the suffix. Most spans require a space (possibly after punctuation).
// A completed code or emphasis run also admits the letters above.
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
    if (
      /^[.,!?;:]? /.test(next.raw) ||
      ((span.type === 'strong' ||
        span.type === 'em' ||
        span.type === 'del' ||
        span.type === 'codespan') &&
        cjkStart.test(next.raw))
    ) {
      index = i + 1;
      cut = offset;
    } else if (span.type !== 'html') {
      break;
    }
  }
  if (!index) return;
  return { kind: 'inline', token, index, pending: pending.slice(cut) };
}

const unsafeLine = /[\r<\u2028\u2029]|\n(?!\p{L})/u;

export function classifyInline(token: Token): OpenInline | undefined {
  if (!isToken(token, 'paragraph')) return;
  const lines = token.raw.includes('\n');
  if (token.raw[0] === '*' ? !strongLabel.test(token.raw) : !/^\p{L}/u.test(token.raw)) return;
  if (lines) {
    if (
      unsafeLine.test(token.text) ||
      (token.raw !== token.text && token.raw !== `${token.text}\n`)
    )
      return;
    const proseTail = literalTail('', token.text.replaceAll('\n', ' '));
    return { kind: 'inline', lines: true, token, index: 0, pending: token.text, proseTail };
  }
  if (token.tokens.length < 2 || token.raw.includes('\r')) return;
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

// This suffix has only literal text and letter-led newlines. A hard
// break consumes all preceding spaces, possibly from earlier writes.
// Never trim the old token in place. It belongs to a published snapshot.
function appendProse(tokens: Token[], last: Tokens.Text, delta: string): Token[] {
  const result = tokens.slice(0, -1);
  const emit = (raw: string) => {
    if (raw) result.push({ type: 'text', raw, text: raw, escaped: false });
  };
  let text = last.raw;
  let start = 0;
  for (let lf = delta.indexOf('\n'); lf >= 0; lf = delta.indexOf('\n', start)) {
    text += delta.slice(start, lf);
    if (text.endsWith('  ')) {
      const body = text.trimEnd();
      emit(body);
      result.push({ type: 'br', raw: `${text.slice(body.length)}\n` });
      text = '';
    } else {
      text += '\n';
    }
    start = lf + 1;
  }
  emit(text + delta.slice(start));
  return result;
}

// Keep every line available for a future Setext underline or GFM table.
// Only a confirmed, exact blank line closes this block. A single trailing
// LF belongs to raw until we see the first character of the next line.
export function continueParagraph(
  state: OpenInline | Extract<OpenLiteral, { kind: 'plain' }>,
  chunk: string,
  lexInline: (source: string) => Token[],
): OpenInline | { kind: 'closed'; token: Tokens.Paragraph; skip: number } | undefined {
  const old = state.token;
  const held = old.raw.length !== old.text.length;
  const input = held ? `\n${chunk}` : chunk;
  const lf = input.indexOf('\n');
  const close = lf >= 0 && input[lf + 1] === '\n';
  if (close && (lf + 2 >= input.length || /\s/.test(input.charAt(lf + 2)))) return;
  const afterLF = !close && input.endsWith('\n');
  const delta = close ? input.slice(0, lf) : afterLF ? input.slice(0, -1) : input;
  if (
    unsafeLine.test(delta) ||
    (state.kind === 'inline' && !state.lines && unsafeLine.test(old.text))
  )
    return;

  if (close && !held && !delta) return { kind: 'closed', token: old, skip: lf + 2 };
  const index = state.kind === 'inline' ? state.index : 0;
  const before = state.kind === 'inline' ? state.pending : old.text;
  const pending = before + delta;
  const text = old.text + delta;
  const raw = afterLF ? `${text}\n` : text;
  let tokens = old.tokens;
  const last = tokens.at(-1);
  const prior = state.kind === 'inline' && state.lines ? state.proseTail : literalTail('', before);
  const proseTail =
    prior === undefined ? undefined : literalTail(prior, delta.replaceAll('\n', ' '));
  if (delta && proseTail !== undefined && isToken(last, 'text')) {
    tokens = appendProse(tokens, last, delta);
  } else if (delta) {
    // Even a letter-led continuation can complete a code span, emphasis,
    // a link or a hard break. Never settle across that uncertain suffix.
    const simple = pending.includes('\n')
      ? !pending.includes('  \n') && plainSpans(pending)
      : simpleSpans(pending);
    const suffix = simple || lexInline(pending);
    tokens = index ? old.tokens.slice(0, index).concat(suffix) : suffix;
  }
  const token = !delta && held === afterLF ? old : { ...old, raw, text, tokens };
  if (close) return { kind: 'closed', token, skip: lf + 2 - Number(held) };
  return { kind: 'inline', lines: true, token, index, pending, proseTail };
}
