import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';

type Example =
  | { kind: 'delta'; tail: number[]; chunk: number[]; candidate: boolean; detect: boolean }
  | { kind: 'interval'; text: string; middle: boolean; tail: boolean };

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'LabelEndVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

let prefixes = 0;
let filtered = 0;
let withoutOpener = 0;
let split = 0;
let resumed = 0;
let rebound = 0;

function replay(row: Example, newline: string) {
  const stream = createIncrementalLexer();
  const html = new Marked(createIncrementalLexer().extension);
  let source = '';
  function write(value: string): [TokensList, TokensList] {
    const delta = value.replaceAll('\n', newline);
    source += delta;
    const actual = stream.write(delta);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(html.parse(source), marked.parse(source), source);
    prefixes++;
    return [actual, expected];
  }
  const [first, saved] = write(row.kind === 'delta' ? String.fromCharCode(...row.tail) : row.text);
  const prior = stream.stats;
  if (row.kind === 'delta') {
    assert.equal(prior.fallback, 0, source);
    const chunk = String.fromCharCode(...row.chunk);
    if (source.endsWith(']') && chunk.startsWith(':')) split++;
    const [after] = write(chunk);
    assert.equal(stream.stats.fallback, Number(row.detect), source);
    if (!row.detect) {
      assert.deepStrictEqual(after.links, saved.links, source);
      if (row.candidate) withoutOpener++;
      else filtered++;
    }
    if (source.startsWith('See [key]')) {
      assert.equal(after.links.key?.href, '/dest');
      assert.equal(after[0]?.type, 'paragraph');
      assert.match(marked.parse(source, { async: false }), /See <a href="\/dest">key<\/a>/);
      rebound++;
    }
  } else {
    assert.equal(prior.fallback, 1, source);
    const [after] = write(' more');
    const retained = !row.middle && !row.tail;
    assert.equal(stream.stats.fallback - prior.fallback, Number(!retained), source);
    assert.equal(stream.stats.full - prior.full, Number(!retained), source);
    if (retained) {
      assert.strictEqual(after[0], first[0]);
      resumed++;
    }
  }
  assert.deepStrictEqual(stream.end(), marked.lexer(source));
  assert.deepStrictEqual(first, saved);
}

for (const line of rows) {
  const row = JSON.parse(line) as Example;
  replay(row, '\n');
  replay(row, '\r\n');
}
assert.equal(rows.length, 490);
assert.equal(prefixes, 1960);
assert.equal(filtered, 242);
assert.equal(withoutOpener, 14);
assert.equal(split, 134);
assert.equal(resumed, 18);
assert.equal(rebound, 158);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} label-end prefixes, ${String(filtered)} filtered by label or destination, ${String(withoutOpener)} without openers, ${String(split)} split markers, ${String(resumed)} resumed intervals and ${String(rebound)} resolved references.`,
);
