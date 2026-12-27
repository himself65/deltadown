import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked, type Token } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  chunk: number[];
  keep: number;
  raw: number[];
  loose: boolean;
  siblings: number[][];
  itemRaw: number[];
  itemText: number[];
  paragraph: boolean;
  spacer: number[];
  spans: { type: string; raw: number[] }[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ItemTailVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8', maxBuffer: 2 * 1024 * 1024 },
);
const decode = (units: number[]) => String.fromCharCode(...units);

function replay(steps: Step[], newline: string) {
  const stream = createIncrementalLexer();
  let source = '';
  let spans: Token[] = [];
  const history = steps.map((step) => {
    const chunk = decode(step.chunk).replaceAll('\n', newline);
    source += chunk;
    const prior = stream.end();
    const actual = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(stream.stats.lexCalls, 1, source);
    const list = tokenAt(actual, 0, 'list');
    assert.equal(list.raw, decode(step.raw));
    assert.equal(list.loose, step.loose);
    assert.equal(list.items.length, step.siblings.length + 1);
    for (const [i, sibling] of step.siblings.entries()) {
      assert.equal(list.items[i]?.raw, decode(sibling));
      if (prior.length) assert.strictEqual(list.items[i], tokenAt(prior, 0, 'list').items[i]);
    }
    const item = list.items.at(-1);
    assert.ok(item);
    assert.equal(item.raw, decode(step.itemRaw));
    assert.equal(item.text, decode(step.itemText));
    assert.equal(item.loose, step.loose);
    assert.equal(item.tokens.length, 1);
    const child = tokenAt(item.tokens, 0, step.paragraph ? 'paragraph' : 'text');
    assert.equal(child.raw, item.text);
    assert.equal(child.text, item.text);
    assert.ok(child.tokens);
    assert.deepStrictEqual(
      child.tokens.map(({ type, raw }) => [type, raw]),
      step.spans.map(({ type, raw }) => [type, decode(raw)]),
    );
    assert.equal(actual[1]?.raw ?? '', decode(step.spacer));
    for (let i = 0; i < step.keep; i++) assert.strictEqual(child.tokens[i], spans[i], source);
    spans = child.tokens;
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
assert.equal(streams.length, 60);
assert.equal(prefixes, 1680);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes of ${String(2 * streams.length)} rich final list items.`,
);

// The proof assumes neutral context and a single ordinary line. Check
// that changing those conditions still gives Marked the full block.
// A nested list is not among them: the body of the outer item reads it.
const rejected: [string, string][] = [
  ['- **Bold** text', '\n  - nested'],
  ['- [ ] **Bold** text', ' words'],
  ['- See <a href="/x">\n- **Bold** text', ' www.example.org'],
  ['[id]: /early\n\n- **Bold** text', ' [id]'],
  ['- **Bold** text', '\t'],
  ['- **Bold** text', '\u00a0'],
  ['- **Bold** [ref]', '\n\n[ref]: /late'],
];
for (const [initial, delta] of rejected) {
  const stream = createIncrementalLexer();
  const prior = stream.write(initial);
  const calls = stream.stats.lexCalls;
  assert.deepStrictEqual(stream.write(delta), marked.lexer(initial + delta));
  assert.ok(stream.stats.lexCalls > calls, initial + delta);
  assert.deepStrictEqual(prior, marked.lexer(initial));
}
