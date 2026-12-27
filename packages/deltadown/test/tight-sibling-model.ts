import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Marked, type Tokens, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  chunk: string;
  raw: string;
  spacer: string;
  items: { raw: string; text: string; spans: { type: string; raw: string }[] }[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TightSiblingVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

function compare(step: Step, tokens: TokensList) {
  const list = tokenAt(tokens, 0, 'list');
  assert.equal(list.loose, false);
  assert.equal(list.ordered, false);
  assert.equal(list.raw, step.raw);
  assert.equal(tokens[1]?.raw ?? '', step.spacer);
  assert.equal(list.items.length, step.items.length);
  for (const [index, item] of list.items.entries()) {
    const expected = step.items[index];
    assert.ok(expected);
    assert.equal(item.raw, expected.raw);
    assert.equal(item.text, expected.text);
    assert.equal(item.task, false);
    assert.equal(item.tokens.length, 1);
    const block = tokenAt(item.tokens, 0, 'text');
    assert.equal(block.raw, expected.text);
    assert.equal(block.text, expected.text);
    assert.deepStrictEqual(
      block.tokens?.map(({ type, raw }) => ({ type, raw })),
      expected.spans,
    );
  }
  return list;
}

function strong(item: Tokens.ListItem) {
  const block = tokenAt(item.tokens, 0, 'text');
  assert.ok(block.tokens);
  return tokenAt(block.tokens, 0, 'strong');
}

let joins = 0;
let reused = 0;
let rejected = 0;
let prefixes = 0;
for (const options of [
  undefined,
  {
    cjkEmphasis: true,
    singleTilde: false,
    cjkUrlBoundary: true,
    tags: { stock: {}, reference: {} },
  },
]) {
  const reader = options ? new Marked(createMarkdownExtension(options)) : new Marked();
  for (const newline of ['\n', '\r\n']) {
    for (const row of vectors) {
      const steps = JSON.parse(row) as (Step | { chunk: string })[];
      const stream = createIncrementalLexer(options);
      const renderer = new Marked(createIncrementalLexer(options).extension);
      const history: [TokensList, TokensList][] = [];
      let source = '';
      let previous: Tokens.List | undefined;
      for (const step of steps) {
        const delta = step.chunk.replaceAll('\n', newline);
        source += delta;
        const before = stream.stats;
        const actual = stream.write(delta);
        const expected = reader.lexer(source);
        assert.deepStrictEqual(actual, expected, source);
        assert.equal(renderer.parse(source), reader.parse(source), source);
        history.push([actual, expected]);
        prefixes++;
        if (!('items' in step)) {
          // A pending space would become part of the earlier item's text.
          assert.equal(stream.stats.full - before.full, 1, source);
          rejected++;
          continue;
        }
        const list = compare(step, actual);
        if (previous) {
          const lf = step.chunk.indexOf('\n');
          assert.equal(stream.stats.lexCalls - before.lexCalls, 1, source);
          assert.equal(stream.stats.lexUnits - before.lexUnits, step.chunk.length - lf - 1, source);
          for (const [index, prior] of previous.items.slice(0, -1).entries()) {
            assert.strictEqual(list.items[index], prior, source);
          }
          const prior = previous.items.at(-1);
          const closed = list.items.at(-2);
          assert.ok(prior && closed);
          assert.notStrictEqual(closed, prior);
          assert.strictEqual(strong(closed), strong(prior), source);
          if (!lf) {
            assert.strictEqual(closed.tokens, prior.tokens, source);
            reused++;
          }
          joins++;
        }
        previous = list;
      }
      stream.reset();
      for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
    }
  }
}
assert.deepStrictEqual(
  [vectors.length, prefixes, joins, reused, rejected],
  [81, 1224, 864, 240, 36],
);
console.log(
  `Lean / JS / Marked agree on ${String(prefixes)} tight list prefixes, with ${String(joins)} new siblings and ${String(rejected)} space rejections.`,
);
