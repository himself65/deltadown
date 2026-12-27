import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
import { tokenAt } from './tokens.ts';

interface TaskItem {
  raw: number[];
  box: number[];
  checked: boolean;
  text: number[];
}

interface TaskStep {
  input: number[];
  raw: number[];
  items: TaskItem[];
  space: number[];
  rest: number[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TaskVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8', maxBuffer: 2 * 1024 * 1024 },
);
const decode = (units: number[]) => String.fromCharCode(...units);

function replay(steps: TaskStep[]) {
  const stream = createIncrementalLexer();
  let previous = '';
  const history = steps.map(({ input, raw, items, space, rest }) => {
    const source = decode(input);
    assert.ok(source.startsWith(previous));
    const prior = stream.end();
    const actual = stream.write(source.slice(previous.length));
    previous = source;
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected);
    assert.equal(stream.stats.lexCalls, 0, source);
    const list = tokenAt(actual, 0, 'list');
    if (prior.length) {
      const before = tokenAt(prior, 0, 'list');
      for (let i = 0; i < before.items.length - 1; i++) {
        assert.strictEqual(list.items[i], before.items[i], source);
      }
    }
    assert.equal(list.raw, decode(raw));
    assert.equal(list.items.length, items.length);
    for (const [index, item] of items.entries()) {
      const emitted = list.items[index];
      assert.ok(emitted);
      assert.equal(emitted.raw, decode(item.raw));
      assert.equal(emitted.text, decode(item.text));
      assert.equal(emitted.checked, item.checked);
      const box = tokenAt(emitted.tokens, 0, 'checkbox');
      assert.equal(box.raw, decode(item.box));
      assert.equal(box.checked, item.checked);
    }
    assert.equal(actual[1]?.raw ?? '', decode(space));
    assert.equal(actual[2]?.raw ?? '', decode(rest));
    return { actual, expected };
  });
  for (const { actual, expected } of history) assert.deepStrictEqual(actual, expected);
}

const streams = vectors.trim().split('\n');
let prefixes = 0;
for (const line of streams) {
  const steps = JSON.parse(line) as TaskStep[];
  replay(steps);
  prefixes += steps.length;
}
assert.equal(streams.length, 324);
assert.equal(prefixes, 1215);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes of ${String(streams.length)} task lists.`,
);

// The partial sibling may still be a plain list item. Compare its exact
// raw and checkbox shape with Marked, including whitespace normalization.
for (const partial of ['-', '- ', '- [', '- [x', '- [x]', '- [x] ', '- [x] Third ']) {
  const stream = createIncrementalLexer();
  const first = '- [ ] Alpha\n- [X] Beta';
  const last = partial.endsWith('Third ') ? '- [x] Third task' : '- [x] Gamma';
  const before = stream.write(first);
  const saved = tokenAt(before, 0, 'list').items[0];
  assert.ok(saved);
  assert.deepStrictEqual(before, marked.lexer(first));
  assert.equal(stream.stats.lexCalls, 0);

  const interrupted = stream.write(`\n${partial}`);
  const source = `${first}\n${partial}`;
  assert.deepStrictEqual(interrupted, marked.lexer(source));
  assert.strictEqual(tokenAt(interrupted, 0, 'list').items[0], saved);
  assert.equal(stream.stats.lexCalls, 1);
  assert.ok(stream.stats.lexUnits > 0 && stream.stats.lexUnits < source.length);

  const after = stream.write(last.slice(partial.length));
  assert.deepStrictEqual(after, marked.lexer(`${first}\n${last}`));
  assert.strictEqual(tokenAt(after, 0, 'list').items[0], saved);
  assert.equal(stream.stats.lexCalls, 1);
  assert.deepStrictEqual(before, marked.lexer(first));
  assert.deepStrictEqual(interrupted, marked.lexer(source));
}
