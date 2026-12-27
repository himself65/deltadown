import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  before: number[];
  source: number[];
  offset: number;
  keep: number;
  promote: boolean;
  clear: boolean;
  reuse: boolean;
  start: number | null;
  raw: number[];
  loose: boolean;
  rows: number[][];
  modes: boolean[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'SiblingVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);

const decode = (units: number[]) => String.fromCharCode(...units);

function replay(example: Example, newline: string) {
  const before = decode(example.before).replaceAll('\n', newline);
  const source = decode(example.source).replaceAll('\n', newline);
  assert.ok(source.startsWith(before));
  const stream = createIncrementalLexer();
  const prior = stream.write(before);
  const initial = marked.lexer(before);
  assert.deepStrictEqual(prior, initial, before);
  const saved = tokenAt(prior, 0, 'list').items.slice(0, example.keep);
  assert.equal(
    saved.reduce((n, item) => n + item.raw.length, 0),
    example.offset,
  );
  const stats = stream.stats;
  const actual = stream.write(source.slice(before.length));
  assert.deepStrictEqual(actual, marked.lexer(source), source);
  assert.deepStrictEqual(prior, initial, before);

  const list = tokenAt(actual, 0, 'list');
  assert.equal(list.start, example.start ?? '');
  assert.equal(list.ordered, example.start !== null);
  assert.equal(list.raw, decode(example.raw));
  assert.equal(list.loose, example.loose);
  assert.deepStrictEqual(
    list.items.map((item) => item.raw),
    example.rows.map(decode),
  );
  assert.deepStrictEqual(
    list.items.map((item) => item.loose),
    example.modes,
  );
  if (example.reuse) {
    for (const [i, item] of saved.entries()) assert.strictEqual(list.items[i], item, source);
    for (const item of list.items) tokenAt(item.tokens, 0, example.loose ? 'paragraph' : 'text');
  }
  if (example.promote) {
    const tail = tokenAt(marked.lexer(decode(example.source.slice(example.offset))), 0, 'list');
    assert.equal(tail.loose, false);
    // Only direct text children change type. Nested lists keep their mode.
    const promoted = tail.items.map((item) => ({
      ...item,
      loose: true,
      tokens: item.tokens.map((child) =>
        child.type === 'text' ? { ...child, type: 'paragraph' } : child,
      ),
    }));
    assert.deepStrictEqual(list.items.slice(example.keep), promoted);
  }
  // A context rejection skips the suffix pass. An unsupported mode
  // change is discovered after parsing the suffix and costs both passes.
  const suffix = example.clear ? example.source.length - example.offset : 0;
  const whole = example.reuse ? 0 : example.source.length;
  assert.equal(stream.stats.lexUnits - stats.lexUnits, suffix + whole, source);
  assert.equal(stream.stats.full - stats.full, Number(!example.reuse), source);
}

const examples = vectors.trim().split('\n');
let reused = 0;
let promotions = 0;
for (const line of examples) {
  const example = JSON.parse(line) as Example;
  replay(example, '\n');
  replay(example, '\r\n');
  if (example.reuse) reused++;
  if (example.promote) promotions++;
}
assert.equal(examples.length, 310);
assert.equal(reused, 227);
assert.equal(promotions, 76);
console.log(
  `Lean / bundled JS / Marked agree on ${String(4 * examples.length)} prefixes of ${String(2 * examples.length)} ordinary lists, including ${String(2 * reused)} sibling joins and ${String(2 * promotions)} promotions.`,
);
