import { Lexer, type Token, type Tokens, type TokensList } from 'marked';
import { linkRun } from './link-run.js';
import { simpleTasks } from './list.js';
import { openFence } from './literals.js';
import { isToken, withLinks } from './snapshot.js';

function literal(text: string): Tokens.Text {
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

// Use the wider grammar only if the ASCII path missed. Relative link
// targets are deliberately small and do not require entity decoding.
const widePhrase =
  /(?:(\*\*?|~~)([\p{L}\p{N}]+(?: [\p{L}\p{N}]+)*)\1|\[([\p{L}\p{N}]+(?: [\p{L}\p{N}]+)*)\]\((\/[a-zA-Z0-9/-]*(?:\?[a-zA-Z0-9]+=[a-zA-Z0-9]+)?)\)|(\x60)([\p{L}\p{N}](?:[\p{L}\p{N} ×-]*[\p{L}\p{N}])?)\5)/uy;
const afterPhrase = /[ .,!?;]/;

// At the end of a write these incomplete delimiters enclose no other
// syntax. They are part of the final text token until a later write
// supplies the missing closer. Never commit that token as a stable span.
const pending = /(?:(?:\*\*?|~~|\x60)[a-zA-Z0-9 ]*|\[[a-zA-Z0-9 ]*(?:\](?:\([a-zA-Z0-9/-]*)?)?)$/y;

/** A nonempty literal gap between two protected atoms on one line. */
export function plainSpan(src: string): Tokens.Text | undefined {
  return hasMarker.test(src) ? undefined : literal(src);
}

/** Table cells can inherit links. Only plain text skips their inline pass. */
export function plainSpans(src: string): Token[] | undefined {
  if (hasMarker.test(src)) return;
  return src ? [literal(src)] : [];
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

// With a space after the closing run, this label has no competing
// delimiter, block opener, link syntax or inline context to carry.
export const strongLabel = /^\*\*([\p{L}\p{N}]+(?: [\p{L}\p{N}]+)*[:：]?)\*\*(?= )/u;

function labeledSpans(line: string, inline: (source: string) => Token[]): Token[] | undefined {
  const match = strongLabel.exec(line);
  if (!match?.[1]) return;
  const [raw, text] = match;
  const rest = line.slice(raw.length);
  const spans = simpleSpans(rest) ?? inline(rest);
  spans.unshift({ type: 'strong', raw, text, tokens: [literal(text)] });
  return spans;
}

// A letter-led single line cannot start a container or definition. Only
// admit simple paragraphs, ATX titles without closing hashes, quoted
// single paragraphs, literal tasks and a final open fence. A lone
// final LF belongs to the outer raw only.
// The last block stays tentative until the normal boundary check commits it.
export function simpleBlocks(
  src: string,
  lex: (source: string) => TokensList,
  inline: (source: string) => Token[],
  previous?: Token,
): TokensList | undefined {
  if (!/^[![#>~\x60*+\p{L}-]/u.test(src)) return;
  const tokens: Token[] = [];
  let start = 0;
  while (start < src.length) {
    if (src[start] === '[' || src[start] === '!') {
      const prior = start === 0 && isToken(previous, 'paragraph') ? previous : undefined;
      const block = linkRun(src, start, inline, prior);
      if (!block) break;
      tokens.push(block);
      start += block.raw.length;
      if (start === src.length) break;
      tokens.push({ type: 'space', raw: '\n\n' });
      start += 2;
      continue;
    }
    if (
      src[start] === '-' ||
      src[start] === '+' ||
      (src[start] === '*' && src[start + 1] !== '*')
    ) {
      const tasks = simpleTasks(
        src,
        start,
        lex,
        start === 0 && isToken(previous, 'list') ? previous : undefined,
      );
      if (!tasks) break;
      tokens.push(tasks);
      start += tasks.raw.length;
      if (start === src.length) break;
      tokens.push({ type: 'space', raw: '\n\n' });
      start += 2;
      continue;
    }
    if (src[start] === '~' || src[start] === '`') {
      const fence = openFence(src.slice(start));
      if (!fence) break;
      tokens.push(fence);
      return withLinks(tokens, Object.create(null));
    }
    const lf = src.indexOf('\n', start);
    const end = lf < 0 ? src.length : lf;
    const terminal = lf === src.length - 1;
    if (lf >= 0 && !terminal && src[lf + 1] !== '\n') break;
    const raw = src.slice(start, terminal ? src.length : end);
    const line = terminal ? raw.slice(0, -1) : raw;
    // HTML can change the anchor state for later blocks. Leave the
    // entire remaining suffix to the same Marked instance in that case.
    if (line.includes('<')) break;
    if (src[start] === '#') {
      const heading = /^(#{1,6}) ([^#\u2028\u2029]+)$/.exec(line);
      if (!heading?.[1] || !heading[2]) break;
      const text = heading[2].trim();
      const spans = simpleSpans(text) ?? inline(text);
      tokens.push({ type: 'heading', raw, depth: heading[1].length, text, tokens: spans });
    } else if (src[start] === '*') {
      const spans = labeledSpans(line, inline);
      if (!spans) break;
      tokens.push({ type: 'paragraph', raw, text: line, tokens: spans });
    } else {
      const quote = line.startsWith('> ');
      const text = quote ? line.slice(2) : line;
      if (!/^\p{L}/u.test(text) || (quote && /[\u2028\u2029]/.test(text))) break;
      const spans = simpleSpans(text) ?? inline(text);
      const paragraph: Tokens.Paragraph = {
        type: 'paragraph',
        raw: quote ? text : raw,
        text,
        tokens: spans,
      };
      if (quote) tokens.push({ type: 'blockquote', raw, text, tokens: [paragraph] });
      else tokens.push(paragraph);
    }
    if (lf < 0 || terminal) return withLinks(tokens, Object.create(null));
    tokens.push({ type: 'space', raw: '\n\n' });
    start = lf + 2;
  }
  if (start === src.length) return withLinks(tokens, Object.create(null));
  // A qualified gap allows reuse even when the next line opens a more
  // complex block. Indentation can instead change ownership of the gap.
  if (!start || /\s/.test(src.charAt(start))) return;
  const suffix = lex(src.slice(start));
  for (const token of suffix) tokens.push(token);
  return withLinks(tokens, suffix.links);
}
