import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';

interface Step {
  chunk: string;
  accepted: boolean | null;
}
interface Example {
  start: string;
  steps: Step[];
}

const lines = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TildeVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

let prefixes = 0;
let accepted = 0;
let rejected = 0;

function check({ start, steps }: Example) {
  const stream = createIncrementalLexer();
  const parser = new Marked(createIncrementalLexer().extension);
  const history: [TokensList, TokensList][] = [];
  let source = '';
  function write(chunk: string) {
    source += chunk;
    const actual = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([actual, expected]);
    prefixes++;
    return actual;
  }
  write(start);
  for (const step of steps) {
    const before = stream.stats;
    const tokens = write(step.chunk);
    // After a failed guard, the whole raw is available to Marked.
    // Further writes test parity independently of the ASCII state.
    if (step.accepted === null) continue;
    const stats = stream.stats;
    assert.equal(stats.literals - before.literals, Number(step.accepted), source);
    if (step.accepted) {
      accepted++;
      assert.equal(stats.lexCalls, before.lexCalls, source);
      assert.equal(stats.inlineCalls, before.inlineCalls, source);
      assert.deepStrictEqual(tokens[0], {
        type: 'paragraph',
        raw: source,
        text: source,
        tokens: [{ type: 'text', raw: source, text: source, escaped: false }],
      });
    } else rejected++;
  }
  assert.deepStrictEqual(stream.end(), marked.lexer(source));
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
}

for (const line of lines) check(JSON.parse(line) as Parameters<typeof check>[0]);

// Existing prose can enter the new state on a fresh pass once the
// first marker arrives. A late closer must still see that marker.
check({
  start: 'About ',
  steps: [
    { chunk: '~5', accepted: null },
    { chunk: ' days', accepted: true },
    { chunk: '~', accepted: false },
  ],
});
assert.equal(lines.length, 90);
assert.equal(prefixes, 209);
assert.equal(accepted, 33);
assert.equal(rejected, 70);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes with ${String(accepted)} ASCII extensions and ${String(rejected)} rejections.`,
);
