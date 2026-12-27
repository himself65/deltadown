import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  raw: string;
  gap: string;
  next: string;
  ordered: boolean;
  independent: boolean;
  more: string[];
  accepted: boolean;
}

const rows: Example[] = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'AdjacentVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n')
  .map((line) => JSON.parse(line) as Example);

let accepted = 0;
let projected = 0;
let checked = 0;
let kept = 0;
let rejected = 0;
let interruptions = 0;

function replay(row: Example, newline: string) {
  const { raw, gap, next, ordered, independent, more } = row;
  const normalize = (s: string) => s.replaceAll('\n', newline);
  const fixed = normalize(raw + gap);
  const count = gap ? 2 : 1;
  let tail = normalize(next);
  const initial = marked.lexer(fixed + tail);
  const separate =
    initial[0]?.type === 'list' &&
    initial[0].raw === raw &&
    (!gap || (initial[1]?.type === 'space' && initial[1].raw === gap)) &&
    initial[count]?.type === 'list';
  assert.equal(separate, independent, fixed + tail);
  if (separate) assert.equal(tokenAt(initial, count, 'list').ordered, ordered);
  const marker = ordered ? /^ {0,3}\d{1,9}[.)] +\S/ : /^ {0,3}[-*+] +[^\s*_-]/;
  const separator = gap ? /^[ \n]+$/.test(gap) && gap.endsWith('\n') : raw.endsWith('\n');
  const valid =
    separate && separator && tokenAt(initial, 0, 'list').ordered !== ordered && marker.test(next);
  assert.equal(valid, row.accepted, fixed + tail);
  if (valid) accepted++;

  const stream = createIncrementalLexer();
  const parser = new Marked(createIncrementalLexer().extension);
  let old: TokensList | undefined;
  const history: [TokensList, TokensList][] = [];
  for (const [i, delta] of ['', ...more].entries()) {
    const chunk = i === 0 ? fixed + tail : normalize(delta);
    if (i > 0) tail += chunk;
    const source = fixed + tail;
    const full = marked.lexer(source);
    if (valid) {
      const joined = marked.lexer(tail);
      joined.unshift(...initial.slice(0, count));
      assert.deepStrictEqual(joined, full, source);
      projected++;
    }

    const before = stream.stats;
    const actual = stream.write(chunk);
    assert.deepStrictEqual(actual, full, source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    if (valid && old) {
      for (let j = 0; j < count; j++) assert.strictEqual(actual[j], old[j], source);
      if (i === 1) {
        // Equality-based reconciliation alone can preserve object identity.
        // A one-character extension here needs at most the second list.
        assert.ok(stream.stats.lexUnits - before.lexUnits <= next.length + delta.length, source);
        kept++;
      }
    }
    if (!valid && separate && i === 1) {
      // A confirmed interrupt can also settle a same-kind list or
      // a decorated marker that the narrower adjacency rule declines.
      const interrupt = /^ {0,3}(?:\d{1,9}[.)] +\S|[-*+] +[*_]{0,3}[^\s|:*_=-])/.test(next);
      assert.equal(stream.stats.full - before.full, Number(!interrupt), source);
      if (interrupt) {
        assert.strictEqual(actual[0], old?.[0], source);
        interruptions++;
      } else rejected++;
    }
    old = actual;
    history.push([actual, full]);
    checked++;
  }
  for (const [actual, full] of history) assert.deepStrictEqual(actual, full);
}
for (const row of rows) for (const nl of ['\n', '\r\n']) replay(row, nl);
assert.equal(rows.length, 48);
assert.equal(accepted, 52);
assert.equal(projected, 312);
assert.equal(checked, 552);
assert.equal(kept, accepted);
assert.equal(interruptions, 14);
assert.equal(rejected, 10);
// The old list is not at the last verified cut. A new character can
// let the previous paragraph absorb what looked like the first list.
for (const nl of ['\n', '\r\n']) {
  const initial = ['A', '0.', '- |'].join(nl);
  const before = marked.lexer(initial);
  const after = marked.lexer(`${initial}>`);
  assert.deepStrictEqual(
    before.map((t) => t.type),
    ['paragraph', 'list', 'list'],
  );
  assert.deepStrictEqual(
    after.map((t) => t.type),
    ['paragraph', 'list'],
  );
  assert.equal(tokenAt(after, 0, 'paragraph').raw, 'A\n0.\n');
  const stream = createIncrementalLexer();
  const old = stream.write(initial);
  const prior = stream.stats;
  assert.deepStrictEqual(stream.write('>'), after);
  assert.equal(stream.stats.full - prior.full, 1);
  assert.deepStrictEqual(old, before);
}
console.log(
  `Lean / bundled JS / Marked agree on ${String(checked)} adjacent list prefixes. Checked ${String(projected)} suffix projections, ${String(kept)} kept cuts, ${String(interruptions)} additional interruptions and ${String(rejected)} rejected cuts.`,
);
