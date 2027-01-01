import type { Token, Tokens, TokensList } from 'marked';
import { linkRun } from './link-run.js';
import { simpleTasks } from './list.js';
import { openFence } from './literals.js';
import { isToken, noLinks, withLinks } from './snapshot.js';
import { literal, plainSpan, simpleSpans } from './spans.js';
import { flatTags } from './tag-inline.js';
import type { TagGrammar } from './tags.js';

/** Table cells can inherit links. Only plain text skips their inline pass. */
export function plainSpans(src: string): Token[] | undefined {
  const span = plainSpan(src);
  return span && (src ? [span] : []);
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
  tags?: TagGrammar,
): TokensList | undefined {
  // A leading pipe alone cannot establish a GFM table. Leave this
  // paragraph provisional so the first line feed reopens the full header.
  if (src.startsWith('|') && !/[\r\n\u2028\u2029]/.test(src)) {
    const span = plainSpan(src);
    if (!span) return;
    return withLinks([{ type: 'paragraph', raw: src, text: src, tokens: [span] }], noLinks());
  }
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
      return withLinks(tokens, noLinks());
    }
    const lf = src.indexOf('\n', start);
    const end = lf < 0 ? src.length : lf;
    const terminal = lf === src.length - 1;
    if (lf >= 0 && !terminal && src[lf + 1] !== '\n') break;
    const raw = src.slice(start, terminal ? src.length : end);
    const line = terminal ? raw.slice(0, -1) : raw;
    // HTML can change the anchor state for later blocks. Leave the
    // entire remaining suffix to the same Marked instance in that case.
    if (line.includes('<')) {
      // A letter-led final line is a paragraph. Only bypass the block
      // queue when every angle bracket belongs to a declared literal.
      if (tags && lf < 0 && /^\p{L}/u.test(line) && !/[\u2028\u2029]/.test(line)) {
        const spans = flatTags(tags, line, true);
        if (spans) {
          tokens.push({ type: 'paragraph', raw, text: line, tokens: spans });
          return withLinks(tokens, noLinks());
        }
      }
      break;
    }
    if (src[start] === '#') {
      const heading = /^(#{1,6}) ([^#\u2028\u2029]+)$/.exec(line);
      if (!heading?.[1] || !heading[2]) break;
      const text = heading[2].trim();
      // Versions of Marked differ in whether other white space belongs to the title.
      if (text !== heading[2].replace(/^[ \t]+|[ \t]+$/g, '')) break;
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
    if (lf < 0 || terminal) return withLinks(tokens, noLinks());
    tokens.push({ type: 'space', raw: '\n\n' });
    start = lf + 2;
  }
  if (start === src.length) return withLinks(tokens, noLinks());
  // A qualified gap allows reuse even when the next line opens a more
  // complex block. Indentation can instead change ownership of the gap.
  if (!start || /\s/.test(src.charAt(start))) return;
  const suffix = lex(src.slice(start));
  for (const token of suffix) tokens.push(token);
  return withLinks(tokens, suffix.links);
}
