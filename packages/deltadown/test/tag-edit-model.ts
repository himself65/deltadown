import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension, isTag, type TagToken } from 'deltadown';
import { Lexer, Marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  source: string;
  raw: string;
  masked: string;
  tag: TagToken;
  checkedClose: string | null;
}

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TagEditVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

const settings = { tags: { stock: {}, ref: {}, reference: { attributes: ['url'] } } };
const reader = new Marked(createMarkdownExtension(settings));
let edits = 0;
let repeated = 0;
let blocks = 0;
let siblings = 0;
let code = 0;
let tags = 0;

for (const line of rows) {
  const { steps, earlier } = JSON.parse(line) as { steps: Step[]; earlier: TagToken[] };
  const stream = createIncrementalLexer(settings);
  const renderer = new Marked(createIncrementalLexer(settings).extension);
  const history: [TokensList, TokensList][] = [];
  let previous: TokensList | undefined;
  for (const { source, raw, masked, tag, checkedClose } of steps) {
    const before = stream.stats;
    const actual = previous ? stream.update(source) : stream.write(source);
    const full = reader.lexer(source);
    assert.deepStrictEqual(actual, full, source);
    assert.equal(renderer.parse(source), reader.parse(source), source);

    // Independent check of the atomic marker and the unchanged outer job.
    const spans = Lexer.lexInline(masked);
    assert.equal(tokenAt(spans, -1, 'html').raw, `<miq${String(earlier.length)}>`, source);
    let slot = 0;
    const restored = spans.slice(0, -1).map((span) => {
      if (span.type !== 'html') return span;
      assert.equal(span.raw, `<miq${String(slot)}>`, source);
      return earlier[slot++];
    });
    assert.equal(slot, earlier.length, source);
    const paragraph = tokenAt(actual, -1, 'paragraph');
    assert.equal(paragraph.raw, raw, source);
    assert.equal(paragraph.text, raw, source);
    assert.deepStrictEqual(paragraph.tokens, [...restored, tag], source);
    assert.equal(paragraph.tokens.map((token) => token.raw).join(''), raw, source);

    if (previous) {
      // Resetting and lexing from scratch can also leave lexCalls at one.
      assert.equal(stream.stats.writes, before.writes + 1, source);
      assert.equal(stream.stats.lexCalls, before.lexCalls, source);
      assert.equal(stream.stats.inlineCalls, before.inlineCalls, source);
      for (const [index, block] of previous.slice(0, -1).entries()) {
        assert.strictEqual(actual[index], block, source);
        blocks++;
      }
      const prior = tokenAt(previous, -1, 'paragraph');
      // After the first edit the same raw prefix and exact closer
      // surround each new body, even across earlier CRLFs.
      if (checkedClose !== null) {
        const old = prior.tokens.at(-1);
        const next = paragraph.tokens.at(-1);
        assert.ok(old && isTag(old) && old.done && next && isTag(next) && next.done, source);
        assert.equal(checkedClose, `</${old.name}>`, source);
        assert.strictEqual(next.attributes, old.attributes, source);
        const opening = old.raw.slice(0, -old.text.length - checkedClose.length);
        assert.equal(old.raw, opening + old.text + checkedClose, source);
        assert.equal(next.raw, opening + next.text + checkedClose, source);
        repeated++;
      }
      assert.notStrictEqual(paragraph, prior, source);
      assert.notStrictEqual(paragraph.tokens.at(-1), prior.tokens.at(-1), source);
      for (const [index, token] of prior.tokens.slice(0, -1).entries()) {
        assert.strictEqual(paragraph.tokens[index], token, source);
        if (token.type === 'codespan') code++;
        if (token.type === 'tag') tags++;
        siblings++;
      }
      edits++;
    }
    history.push([actual, full]);
    previous = actual;
  }
  assert.deepStrictEqual(stream.end(), previous);
  stream.reset();
  for (const [old, expected] of history) assert.deepStrictEqual(old, expected, line);
}
assert.deepStrictEqual(
  [rows.length, edits, repeated, blocks, siblings, code, tags],
  [36, 252, 216, 336, 798, 126, 210],
);
console.log(
  `Lean / JS / configured Marked agree on ${String(edits)} closed tag edits (${String(repeated)} repeated) with ${String(blocks)} retained blocks and ${String(siblings)} retained inline siblings, including ${String(code)} code spans.`,
);
