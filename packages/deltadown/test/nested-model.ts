import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  input: number[];
  rows: number[][];
  checked: boolean[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'NestedVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);

const decode = (units: number[]) => String.fromCharCode(...units);

function replay(steps: Step[], newline: string) {
  const stream = createIncrementalLexer();
  let previous = '';
  const history = steps.map(({ input, rows, checked }) => {
    const source = decode(input).replaceAll('\n', newline);
    assert.ok(source.startsWith(previous));
    const prior = stream.end();
    const units = stream.stats.lexUnits;
    const actual = stream.write(source.slice(previous.length));
    previous = source;
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected);
    const list = tokenAt(actual, 0, 'list');
    assert.deepStrictEqual(
      list.items.map((item) => item.raw),
      rows.map(decode),
    );
    assert.deepStrictEqual(
      list.items.map((item) => item.checked),
      checked,
    );
    if (prior.length) {
      assert.ok(stream.stats.lexUnits - units < input.length);
      const before = tokenAt(prior, 0, 'list');
      for (let i = 0; i < before.items.length - 1; i++) {
        assert.strictEqual(list.items[i], before.items[i]);
      }
    }
    return { actual, expected };
  });
  for (const { actual, expected } of history) assert.deepStrictEqual(actual, expected);
}

const streams = vectors.trim().split('\n');
let prefixes = 0;
for (const line of streams) {
  const steps = JSON.parse(line) as Step[];
  replay(steps, '\n');
  replay(steps, '\r\n');
  prefixes += 2 * steps.length;
}
assert.equal(streams.length, 9);
assert.equal(prefixes, 72);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes of ${String(2 * streams.length)} nested task lists.`,
);

// A partial child marker can retokenize the last task as a Setext
// heading. Its matching inline job then steals the first task's turn.
const stream = createIncrementalLexer();
const source = '- [ ] A\n  - Child\n- [x] B';
const before = stream.write(source);
const full = stream.stats.full;
const interrupted = stream.write('\n  -');
assert.deepStrictEqual(interrupted, marked.lexer(`${source}\n  -`));
assert.equal(stream.stats.full, full + 1);
const head = tokenAt(before, 0, 'list').items[0];
assert.notDeepStrictEqual(tokenAt(interrupted, 0, 'list').items[0], head);
assert.deepStrictEqual(stream.write(' End'), marked.lexer(`${source}\n  - End`));
assert.deepStrictEqual(before, marked.lexer(source));
assert.deepStrictEqual(interrupted, marked.lexer(`${source}\n  -`));
