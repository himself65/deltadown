import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';

interface Example {
  kind: 'probe' | 'withdraw' | 'edge' | 'context';
  steps: { chunk: string; markers: { at: number; reject: boolean }[] }[];
}

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'LogMarkerVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

let prefixes = 0;
let skipped = 0;
let entered = 0;
let withdrawn = 0;
let resumed = 0;

function replay({ kind, steps }: Example, newline: string) {
  const stream = createIncrementalLexer();
  const rendered = createIncrementalLexer();
  const parser = new Marked(rendered.extension);
  const history: [TokensList, TokensList, TokensList][] = [];
  let source = '';
  let normalized = '';
  let count = 0;
  let bound = false;
  for (const { chunk, markers } of steps) {
    prefixes++;
    const raw = chunk.replaceAll('\n', newline);
    source += raw;
    normalized += chunk;
    const before = stream.stats;
    const actual = stream.write(raw);
    const expected = marked.lexer(source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([actual, rendered.end(), expected]);
    for (const [direct, parsed, stock] of history) {
      assert.deepStrictEqual(direct, stock, source);
      assert.deepStrictEqual(parsed, stock, source);
    }

    assert.deepStrictEqual(
      markers.map((marker) => marker.at),
      Array.from(normalized.matchAll(/\]:/g), (match) => match.index),
    );
    for (const marker of markers) {
      const right = normalized.slice(marker.at + 2);
      assert.equal(marker.reject, /^ *[^<\s][^\s]* +[A-Za-z]/.test(right.slice(0, 128)), source);
      // Isolate this occurrence, independent of earlier titles and labels.
      if (marker.reject)
        assert.equal(Lexer.rules.block.gfm.def.test(`[x]:${right}`), false, source);
    }

    const first = markers[0];
    if (kind === 'probe' && first && count === 0) {
      assert.equal(stream.stats.fallback - before.fallback, Number(!first.reject), source);
      if (first.reject) skipped++;
      else entered++;
    }
    count = markers.length;
    if (kind !== 'withdraw' && kind !== 'edge') continue;
    if (!first) continue;
    if (bound && !actual.links.info) {
      if (kind === 'edge') {
        const length = normalized.length - first.at - 2;
        assert.ok(length === 128 || length === 129);
        assert.equal(first.reject, length === 128, source);
      } else assert.equal(first.reject, true, source);
      assert.equal(stream.stats.fallback - before.fallback, 1, source);
      withdrawn++;
    }
    bound = Boolean(actual.links.info);
    if (chunk === ' more') {
      assert.equal(bound, false, source);
      assert.equal(stream.stats.fallback - before.fallback, Number(!first.reject), source);
      if (first.reject) resumed++;
    }
  }
}

for (const row of rows) {
  const example = JSON.parse(row) as Example;
  replay(example, '\n');
  replay(example, '\r\n');
}
assert.equal(rows.length, 98);
assert.equal(prefixes, 542);
assert.equal(skipped, 52);
assert.equal(entered, 100);
assert.equal(withdrawn, 12);
assert.equal(resumed, 10);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes, ${String(skipped)} rejected markers and ` +
    `${String(entered)} entries into recovery. ${String(withdrawn)} previous bindings were removed and ${String(resumed)} streams resumed.`,
);

// On the next line '>' can be a quote prefix, not a destination.
// A stale prior reference is visible even when links already agree.
for (const nl of ['\n', '\r\n']) {
  const stream = createIncrementalLexer();
  let source = '';
  for (const part of [`[x]${nl}${nl}> [x]`, `:${nl}> foo`, 'x']) {
    source += part;
    assert.deepStrictEqual(stream.write(part), marked.lexer(source), source);
  }
}
