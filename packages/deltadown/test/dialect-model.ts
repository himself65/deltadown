import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Marked } from 'marked';

interface Example {
  enabled: boolean;
  kind: 'inline' | 'list' | 'fence';
  tail: string;
  chunk: string;
  pending: string;
  replay: boolean;
  input: string;
}

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'DialectVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

let discarded = 0;
let fences = 0;
for (const row of rows) {
  const { enabled, kind, tail, chunk, pending, replay, input } = JSON.parse(row) as Example;
  const options = { cjkEmphasis: enabled, singleTilde: false, cjkUrlBoundary: true };
  const stream = createIncrementalLexer(options);
  const reference = new Marked(createMarkdownExtension(options));
  const old = stream.write(tail);
  const before = stream.stats;
  assert.deepStrictEqual(stream.write(chunk), reference.lexer(tail + chunk), row);
  assert.deepStrictEqual(old, reference.lexer(tail), row);
  const after = stream.stats;
  const units = after.inlineUnits - before.inlineUnits + after.lexUnits - before.lexUnits;
  if (kind === 'fence') {
    assert.equal(units, 0, row);
    assert.equal(after.literals - before.literals, 1, row);
    fences++;
  } else {
    assert.equal(input, (replay ? tail : pending) + chunk, row);
    // A rejected cut in an item re-reads the item, but not its marker.
    if (kind === 'list' && replay) assert.ok(units > 0 && units < input.length, row);
    else assert.equal(units, input.length, row);
    assert.equal(after.lexCalls - before.lexCalls + after.inlineCalls - before.inlineCalls, 1, row);
    if (replay) discarded++;
  }
}
assert.deepStrictEqual([rows.length, discarded, fences], [70, 25, 4]);
console.log(
  `Lean / JS / configured Marked agree on ${String(rows.length)} cursor decisions, including ${String(discarded)} rejected cuts and ${String(fences)} fence appends.`,
);
