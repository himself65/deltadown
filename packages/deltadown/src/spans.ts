import { Lexer, type Token, type Tokens } from 'marked';

export function literal(text: string): Tokens.Text {
  return { type: 'text', raw: text, text, escaped: false };
}

// Start at a possible opener, never skip over an unrecognized one. The
// inner words have no delimiter, mask or URL syntax. Require a space
// or start of input on the left (no image prefix), and a space, ASCII
// punctuation or end of input on the right (unambiguous closing run).
const marker = /[\\\x60*_[~<@&]|:\/\/|www\./gi;
// Bare scheme URLs require ://. Both mailto and xmpp require @.
// Recheck the entire unsettled input when the next chunk arrives.
const hasMarker = new RegExp(marker.source, 'i');
// Delimiters may be adjacent to unspaced CJK prose. Check one BMP
// character on each side. Surrogate boundaries and more complex markup
// still delegate. The contents start and end with a letter or a number.
const eastAsian = /[\u3041-\u3096\u30a1-\u30fa\u3400-\u9fff\uac00-\ud7a3，。？！、：；]/;
const phrase =
  /(?:(\*\*?|~~|\x60)([a-zA-Z0-9]+(?: [a-zA-Z0-9]+)*)\1|\[([a-zA-Z0-9]+(?: [a-zA-Z0-9]+)*)\]\((\/[a-zA-Z0-9/-]*)\))(?=[ .,!?;]|$)/y;

// For emphasis and deletion, words can also be joined by one hyphen.
// Relative links keep the narrower label grammar and need no entity decoding.
const widePhrase =
  /(?:(\*\*?|~~)([\p{L}\p{N}]+(?:[ -][\p{L}\p{N}]+)*)\1|\[([\p{L}\p{N}]+(?: [\p{L}\p{N}]+)*)\]\((\/[a-zA-Z0-9/-]*(?:\?[a-zA-Z0-9]+=[a-zA-Z0-9]+)?)\)|(\x60)([\p{L}\p{N}](?:[\p{L}\p{N} ×-]*[\p{L}\p{N}])?)\5)/uy;
const afterPhrase = /[ .,!?;]/;

// A write may stop inside a Unicode word or at a hyphen. No body
// character can close its opener. Keep this text provisional until
// the next write checks the entire span, including any new delimiter.
const pending =
  /(?:(?:\*\*?|~~|\x60)[\p{L}\p{N} -]*|\[[a-zA-Z0-9 ]*(?:\](?:\([a-zA-Z0-9/-]*)?)?)$/uy;

/** A nonempty literal gap between two protected atoms on one line. */
export function plainSpan(src: string): Tokens.Text | undefined {
  return hasMarker.test(src) ? undefined : literal(src);
}

// Marked fills the arrays it attached to blocks earlier, in queue order.
// Handle only fresh, single-line jobs. Tasks can prefill a checkbox, and
// an earlier HTML tag can change how subsequent inline text is parsed.
export class BlockLexer extends Lexer {
  plainJobs = 0;
  spanJobs = 0;

  override inlineTokens(src: string, tokens?: Token[]): Token[] {
    if (
      tokens?.length === 0 &&
      src &&
      !this.state.inLink &&
      !this.state.inRawBlock &&
      !src.includes('\n') &&
      !src.includes('\r')
    ) {
      if (!hasMarker.test(src)) {
        tokens.push(literal(src));
        this.plainJobs++;
        return tokens;
      }
      // Skip links even when a definition has not yet arrived. These
      // jobs must leave the lexer's link and anchor state untouched.
      if (!src.includes('[')) {
        const spans = simpleSpans(src);
        if (spans) {
          for (const span of spans) tokens.push(span);
          this.spanJobs++;
          return tokens;
        }
      }
    }
    return super.inlineTokens(src, tokens);
  }
}

// The caller supplies a single line without inherited definitions or
// anchor state. Both sticky matches start exactly at the current marker.
export function simpleSpans(src: string): Token[] | undefined {
  marker.lastIndex = 0;
  const spans: Token[] = [];
  let offset = 0;
  while (marker.test(src)) {
    // All accepted markers are a single code unit. Scheme URLs and
    // www. end in slash or dot and always require the normal inline pass.
    const start = marker.lastIndex - 1;
    const opener = src[start];
    if (opener !== '*' && opener !== '[' && opener !== '~' && opener !== '`') return;
    if (start && src[start - 1] !== ' ' && !eastAsian.test(src.charAt(start - 1))) return;
    phrase.lastIndex = start;
    let hit = phrase.exec(src);
    if (!hit) {
      widePhrase.lastIndex = start;
      hit = widePhrase.exec(src);
      if (hit && widePhrase.lastIndex !== src.length) {
        const after = src.charAt(widePhrase.lastIndex);
        if (!afterPhrase.test(after) && !eastAsian.test(after)) return;
      }
    }
    if (!hit) {
      // At the start of a whole job, two stars without a closer are
      // literal. One closer pairs with the second star. Keep the first
      // star as text so the next write can reopen the entire run.
      if (!start && opener === '*' && src[1] === '*') {
        const partial = /^\*\*([\p{L}\p{N}]+(?: [\p{L}\p{N}]+)*)(\*?)$/u.exec(src);
        if (partial?.[1]) {
          if (!partial[2]) return [literal(src)];
          const text = partial[1];
          return [literal('*'), { type: 'em', raw: src.slice(1), text, tokens: [literal(text)] }];
        }
      }
      pending.lastIndex = start;
      // An unresolved reference at offset zero can produce a text token
      // without 'escaped'. Only append to an existing literal text run.
      if (start === offset || !pending.test(src)) return;
      break;
    }
    const raw = hit[0];
    const delimiter = hit[1] ?? hit[5];
    const text = hit[2] ?? hit[3] ?? hit[6];
    if (!text) return;
    if (start > offset) spans.push(literal(src.slice(offset, start)));
    if (hit[4]) {
      spans.push({ type: 'link', raw, href: hit[4], title: null, text, tokens: [literal(text)] });
    } else if (delimiter === '\x60') {
      spans.push({ type: 'codespan', raw, text });
    } else {
      const type = delimiter === '*' ? 'em' : delimiter === '**' ? 'strong' : 'del';
      spans.push({ type, raw, text, tokens: [literal(text)] });
    }
    offset = start + raw.length;
    marker.lastIndex = offset;
  }
  if (offset < src.length) spans.push(literal(src.slice(offset)));
  return spans;
}
