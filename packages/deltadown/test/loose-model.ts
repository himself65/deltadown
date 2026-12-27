import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked, type Tokens } from 'marked';
import { tokenAt } from './tokens.ts';

interface Item {
  raw: number[];
  text: number[];
  paragraph: boolean;
  childRaw: number[];
  childText: number[];
  checkbox: number[];
  checked: boolean;
  literal: number[];
}

interface Step {
  input: number[];
  raw: number[];
  loose: boolean;
  items: Item[];
  space: number[];
  rest: number[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'LooseVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8', maxBuffer: 2 * 1024 * 1024 },
);

const decode = (units: number[]) => String.fromCharCode(...units);

function checkItem(got: Tokens.ListItem, item: Item) {
  assert.equal(got.raw, decode(item.raw));
  assert.equal(got.text, decode(item.text));
  assert.equal(got.loose, item.paragraph);
  assert.equal(got.checked, item.checked);
  const child = item.paragraph
    ? tokenAt(got.tokens, 0, 'paragraph')
    : tokenAt(got.tokens, 1, 'text');
  assert.equal(child.raw, decode(item.childRaw));
  assert.equal(child.text, decode(item.childText));
  assert.ok(child.tokens);
  const box = tokenAt(item.paragraph ? child.tokens : got.tokens, 0, 'checkbox');
  assert.equal(box.raw, decode(item.checkbox));
  assert.equal(box.checked, item.checked);
  const text = tokenAt(child.tokens, item.paragraph ? 1 : 0, 'text');
  assert.equal(text.raw, decode(item.literal));
  assert.equal(text.text, decode(item.literal));
}

function replay(steps: Step[], newline: string) {
  const stream = createIncrementalLexer();
  let previous = '';
  const history = steps.map(({ input, raw, loose, items, space, rest }) => {
    const source = decode(input).replaceAll('\n', newline);
    assert.ok(source.startsWith(previous));
    const before = stream.end();
    const actual = stream.write(source.slice(previous.length));
    previous = source;
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected);
    assert.equal(stream.stats.lexCalls, 0, source);
    const list = tokenAt(actual, 0, 'list');
    assert.equal(list.raw, decode(raw));
    assert.equal(list.loose, loose);
    assert.equal(list.items.length, items.length);
    for (const [i, item] of items.entries()) {
      const emitted = list.items[i];
      assert.ok(emitted);
      checkItem(emitted, item);
    }
    if (before.length) {
      const prior = tokenAt(before, 0, 'list');
      for (let i = 0; i < prior.items.length - 1; i++) {
        if (prior.loose === loose) assert.strictEqual(list.items[i], prior.items[i], source);
        else assert.notStrictEqual(list.items[i], prior.items[i], source);
      }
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
  const steps = JSON.parse(line) as Step[];
  replay(steps, '\n');
  replay(steps, '\r\n');
  prefixes += 2 * steps.length;
}
assert.equal(streams.length, 72);
assert.equal(prefixes, 1008);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes of ${String(2 * streams.length)} task lists with varying separators.`,
);
