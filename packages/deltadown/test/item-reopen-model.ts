import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Marked, type Token, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  chunk: string;
  raw: string;
  loose: boolean;
  spacer: string;
  itemRaw: string;
  body: string;
  retained: boolean;
  spans: { type: string; raw: string }[];
}

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ItemReopenVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

let prefixes = 0;
let retained = 0;
let singleSpace = 0;
let doubleSpace = 0;
for (const options of [
  undefined,
  { cjkEmphasis: true, singleTilde: false, cjkUrlBoundary: true, tags: { stock: {} } },
]) {
  const reader = options ? new Marked(createMarkdownExtension(options)) : new Marked();
  for (const row of rows) {
    const steps = JSON.parse(row) as Step[];
    const first = steps[0];
    assert.ok(first);
    if (first.chunk.endsWith('**Item ')) singleSpace++;
    if (first.chunk.endsWith('**Item  ')) doubleSpace++;
    const stream = createIncrementalLexer(options);
    const history: [TokensList, TokensList][] = [];
    let source = '';
    let prior: Token | undefined;
    for (const step of steps) {
      source += step.chunk;
      const previous = stream.end();
      const actual = stream.write(step.chunk);
      const expected = reader.lexer(source);
      assert.deepStrictEqual(actual, expected, source);
      assert.equal(stream.stats.lexCalls, 1, source);
      const list = tokenAt(actual, 0, 'list');
      assert.equal(list.raw, step.raw);
      assert.equal(list.loose, step.loose);
      assert.equal(actual[1]?.raw ?? '', step.spacer);
      if (previous.length) assert.strictEqual(list.items[0], tokenAt(previous, 0, 'list').items[0]);
      const item = list.items.at(-1);
      assert.ok(item);
      assert.equal(item.raw, step.itemRaw);
      assert.equal(item.text, step.body);
      const block = tokenAt(item.tokens, 0, step.loose ? 'paragraph' : 'text');
      assert.equal(block.raw, step.body);
      assert.equal(block.text, step.body);
      assert.ok(block.tokens);
      assert.deepStrictEqual(
        block.tokens.map(({ type, raw }) => ({ type, raw })),
        step.spans,
        source,
      );
      if (step.retained) {
        assert.strictEqual(tokenAt(block.tokens, 0, 'strong'), prior, source);
        retained++;
      }
      prior = block.tokens[0];
      history.push([actual, expected]);
      prefixes++;
    }
    stream.reset();
    for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
  }
}
assert.deepStrictEqual([rows.length, prefixes, retained], [60, 1520, 720]);
assert.deepStrictEqual([singleSpace, doubleSpace], [20, 20]);
console.log(
  `Lean / JS / Marked agree on ${String(prefixes)} provisional list prefixes with ${String(retained)} stable spans after handoff.`,
);
