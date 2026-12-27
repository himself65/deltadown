import { Lexer, type Token, type Tokens, type TokensList } from 'marked';
import { withLinks } from './snapshot.js';

function literal(text: string): Tokens.Text {
  return { type: 'text', raw: text, text, escaped: false };
}

// Start at a possible opener, never skip over an unrecognized one. The
// inner words have no delimiter, mask or URL syntax. Require a space
// or start of input on the left (no image prefix), and a space, ASCII
// punctuation or end of input on the right (unambiguous closing run).
const marker = /[\\\x60*_[~<@:&]|www\./gi;
const phrase =
  /(?:(\*\*?|~~|\x60)([a-zA-Z0-9]+(?: [a-zA-Z0-9]+)*)\1|\[([a-zA-Z0-9]+(?: [a-zA-Z0-9]+)*)\]\((\/[a-zA-Z0-9/-]*)\))(?=[ .,!?;]|$)/y;

// At the end of a write these incomplete delimiters enclose no other
// syntax. They are part of the final text token until a later write
// supplies the missing closer. Never commit that token as a stable span.
const pending = /(?:(?:\*\*?|~~|\x60)[a-zA-Z0-9 ]*|\[[a-zA-Z0-9 ]*(?:\](?:\([a-zA-Z0-9/-]*)?)?)$/y;

/** Table cells can inherit links. Only plain text skips their inline pass. */
export function plainSpans(src: string, output?: Token[]): Token[] | undefined {
  marker.lastIndex = 0;
  if (marker.test(src)) return;
  const tokens = output ?? [];
  if (src) tokens.push(literal(src));
  return tokens;
}

// Marked fills the arrays it attached to blocks earlier, in queue order.
// Handle only fresh, single-line jobs. Tasks can prefill a checkbox, and
// an earlier HTML tag can change how subsequent inline text is parsed.
export class BlockLexer extends Lexer {
  plainJobs = 0;

  override inlineTokens(src: string, tokens?: Token[]): Token[] {
    if (
      tokens?.length === 0 &&
      src &&
      !this.state.inLink &&
      !this.state.inRawBlock &&
      !src.includes('\n') &&
      !src.includes('\r') &&
      plainSpans(src, tokens)
    ) {
      this.plainJobs++;
      return tokens;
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
  for (let match = marker.exec(src); match; match = marker.exec(src)) {
    const start = match.index;
    if (start && src[start - 1] !== ' ') return;
    phrase.lastIndex = start;
    const hit = phrase.exec(src);
    if (!hit) {
      pending.lastIndex = start;
      // An unresolved reference at offset zero can produce a text token
      // without 'escaped'. Only append to an existing literal text run.
      if (start === offset || !pending.test(src)) return;
      break;
    }
    const raw = hit[0];
    const delimiter = hit[1];
    const text = hit[2] ?? hit[3];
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
    offset = phrase.lastIndex;
    marker.lastIndex = offset;
  }
  if (offset < src.length) spans.push(literal(src.slice(offset)));
  return spans;
}

// A letter-led single line cannot start a container or definition. Only
// admit simple paragraphs, ATX titles without closing hashes and quoted
// single paragraphs. A lone final LF belongs to the outer raw only.
// The last block stays tentative until the normal boundary check commits it.
export function simpleBlocks(
  src: string,
  lex: (source: string) => TokensList,
  inline: (source: string) => Token[],
): TokensList | undefined {
  if (!/^[#>\p{L}]/u.test(src)) return;
  const tokens: Token[] = [];
  let start = 0;
  while (start < src.length) {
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
