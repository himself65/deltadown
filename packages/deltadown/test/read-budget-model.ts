import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';

type Charge = [length: number, reads: number[]];
interface Example {
  chunks: string[];
  charges: Charge[];
}

let exact = 0;
let prefixes = 0;
let double = 0;

function check(chunks: string[], charges?: Charge[]) {
  const stream = createIncrementalLexer();
  let source = '';
  let lengths = 0;
  for (const [i, chunk] of chunks.entries()) {
    const before = stream.stats;
    source += chunk;
    assert.deepStrictEqual(stream.write(chunk), marked.lexer(source), source);
    const after = stream.stats;
    const calls = after.lexCalls - before.lexCalls;
    const units = after.lexUnits - before.lexUnits;
    const length = source.replace(/\r\n?/g, '\n').length;
    assert.ok(calls <= 2 && units <= calls * length, source);
    lengths += length;
    assert.ok(after.lexCalls <= 2 * (i + 1) && after.lexUnits <= 2 * lengths, source);
    if (charges) {
      const step = charges[i];
      assert.ok(step);
      const [expected, reads] = step;
      assert.equal(length, expected, source);
      assert.ok(
        reads.every((n) => n <= length),
        source,
      );
      // Public counters expose the aggregate for a write, not individual input lengths.
      assert.equal(calls, reads.length, source);
      assert.equal(
        units,
        reads.reduce((sum, n) => sum + n, 0),
        source,
      );
      if (calls === 2) double++;
      exact++;
    }
    prefixes++;
  }
}

const lines = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ReadBudgetVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');
for (const line of lines) {
  const { chunks, charges } = JSON.parse(line) as Example;
  assert.equal(chunks.length, charges.length);
  check(chunks, charges);
  if (!chunks.some((s) => s.includes('\r'))) {
    check(
      chunks.map((s) => s.replaceAll('\n', '\r\n')),
      charges,
    );
  }
  check(chunks.join('').split(''));
}
for (const source of [
  '> 🔎\r\n> - list\r\n> - [ref]\r\n\r\n[ref]: /url',
  '- [x] a\n  - inner\n- [ ] b\n  - child\n\nNext',
  'Intro\n\n- [x] a\n- [ ] b\n- [x]\n\n# End',
])
  check(source.split(''));
assert.equal(exact, 28);
assert.equal(double, 4);
console.log(
  `Checked block input bounds on ${String(prefixes)} prefixes, including ${String(exact)} Lean predictions and ${String(double)} two-call recoveries.`,
);
