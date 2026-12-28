import { Lexer, marked, type Token, type Tokens } from 'marked';
import { expect, it } from 'vitest';
import { classifyInline } from '../src/inline.js';

// The law `resume` of proofs/Incremental/Quick.lean. The proof takes the cut that `advance`
// finds in a paragraph, and this test shows that no later text changes the spans before it.
const pieces = [
  ...['a', 'b ', ' ', '*', '**', '_', '__', '`', '``', '~', '~~', '[k]', '[', ']', '(/u)', '('],
  ...['![i](/i)', '[l](/u "t")', '\\', '\\*', '<b>', '</b>', '<', '>', '&', '&amp;', '&#', '9;'],
  ...['http://x.y', 'www.', 'c@d', '.e', '.', ',', '!', '猫', '，', '𝒳', '\ufe01', '\u00a0', '|'],
  ...['a_', '*"* ', '**.b** ', '**s** ', '*e*, ', '`c` ', '~~d~~ ', '_u_ ', '\u2028', '"', ':'],
  ...['\n', '\nb ', '  \n', '\n *c* '],
];
let state = 7;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
const text = (most: number) =>
  Array.from({ length: 1 + random(most) }, () => pieces[random(pieces.length)]).join('');

/** Marked joins the literal start with a first span of text. */
function join(head: Tokens.Text | undefined, spans: Token[]): Token[] | undefined {
  const first = spans[0];
  if (!head) return spans;
  if (first?.type !== 'text') return [head, ...spans];
  const next = first as Tokens.Text;
  // A numeric reference in the new text also escapes an earlier '&'.
  if (next.text !== next.raw && head.raw.includes('&')) return undefined;
  return [{ ...head, raw: head.raw + next.raw, text: head.text + next.text }, ...spans.slice(1)];
}

it('settles only spans that no later text can change', () => {
  let cuts = 0;
  let joined = 0;
  for (let i = 0; i < 300_000; i++) {
    const line = `a${text(8)}`;
    const token = marked.lexer(line)[0];
    const open = token && classifyInline(token);
    if (!open || token.raw !== line) continue;
    cuts++;
    const kept = open.token.tokens.slice(0, open.index);
    const before = [...kept, ...(open.head ? [open.head] : [])].map(({ raw }) => raw).join('');
    expect(before + open.pending).toBe(open.token.text);
    for (const chunk of [text(2), text(5)]) {
      const more = line + chunk;
      // The conditions of `prose`. A line of another block, for instance, ends the paragraph.
      const [next, other] = marked.lexer(more);
      if (next?.type !== 'paragraph' || other || (more.includes('\n') && /[<\u2028]/.test(more)))
        continue;
      const paragraph = next as Tokens.Paragraph;
      if (!paragraph.text.startsWith(open.token.text)) continue;
      const delta = paragraph.text.slice(open.token.text.length);
      const rest = join(open.head, Lexer.lexInline(open.pending + delta));
      if (!rest) continue;
      expect([...kept, ...rest], JSON.stringify([line, chunk])).toEqual(paragraph.tokens);
      joined++;
    }
  }
  expect(cuts).toBeGreaterThan(100_000);
  expect(joined).toBeGreaterThan(200_000);
}, 60_000);
