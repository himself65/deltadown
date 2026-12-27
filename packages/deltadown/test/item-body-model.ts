import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  chunk: string;
  raw: string;
  item: string;
  body: string;
  spacer: string;
  pending: string;
  code: string | null;
}
interface Example {
  steps: Step[];
  loose: boolean;
  fixed: string;
  short: string;
}

let projected = 0;
let fences = 0;
let paragraphs = 0;
let gaps = 0;
let rejected = 0;

function replay({ steps, loose, fixed, short }: Example, newline: string) {
  const stream = createIncrementalLexer();
  const parser = new Marked(createIncrementalLexer().extension);
  const history: [TokensList, TokensList][] = [];
  let source = '';
  function write(chunk: string) {
    const delta = chunk.replaceAll('\n', newline);
    source += delta;
    const actual = stream.write(delta);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([actual, expected]);
    return actual;
  }

  for (const step of steps) {
    const before = stream.end();
    const prior = stream.stats;
    const actual = write(step.chunk);
    const list = tokenAt(actual, 0, 'list');
    const item = list.items.at(-1);
    assert.ok(item);
    assert.equal(list.raw, step.raw);
    assert.equal(list.loose, loose);
    assert.equal(item.loose, loose);
    assert.equal(item.raw, step.item);
    assert.equal(item.text, step.body);
    assert.equal(actual[1]?.raw ?? '', step.spacer);
    assert.equal(
      String(list.items[0]?.raw) + step.item + step.pending,
      source.replace(/\r\n/g, '\n'),
    );
    const keep = loose ? 2 : 1;
    assert.equal(
      item.tokens
        .slice(0, keep)
        .map((t) => t.raw)
        .join(''),
      fixed,
    );
    if (step.code !== null) {
      const child = tokenAt(item.tokens, keep, 'code');
      assert.equal(child.raw, step.body.slice(fixed.length));
      assert.equal(child.text, step.code);
    } else {
      // The same suffix can tokenize differently at the top level.
      const lexer = new Lexer();
      lexer.state.top = false;
      const suffix = lexer.lex(step.body.slice(fixed.length));
      assert.deepStrictEqual(
        item.tokens.slice(keep),
        suffix.map((t) => (t.type === 'text' ? { ...t, type: 'paragraph' } : t)),
      );
    }
    projected++;
    if (!before.length) continue;
    const previous = tokenAt(before, 0, 'list');
    const old = previous.items.at(-1);
    assert.ok(old);
    assert.strictEqual(list.items[0], previous.items[0], source);
    for (const [i, child] of old.tokens.slice(0, -1).entries()) {
      assert.strictEqual(item.tokens[i], child, source);
    }
    const delta = step.body.slice(old.text.length);
    const units = stream.stats.lexUnits - prior.lexUnits;
    if (!delta) {
      assert.strictEqual(item, old, source);
      assert.equal(units, 0, source);
      gaps++;
    } else if (step.code !== null) {
      assert.equal(units, 0, source);
      fences++;
    } else {
      const tail = tokenAt(old.tokens, -1, 'paragraph');
      // Plain text extends the last paragraph without the lexer.
      assert.ok(units <= tail.raw.length + delta.length, source);
      paragraphs++;
    }
  }
  const calls = stream.stats.lexCalls;
  write(short);
  assert.ok(stream.stats.lexCalls > calls, source);
  rejected++;
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
}

const lines = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ItemBodyVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');
for (const line of lines) {
  const example = JSON.parse(line) as Example;
  replay(example, '\n');
  replay(example, '\r\n');
}
assert.equal(projected, 1020);
assert.equal(fences, 360);
assert.equal(paragraphs, 70);
assert.equal(gaps, 540);
assert.equal(rejected, 50);

// An apparent closer can reopen. A following number can begin a nested
// list even where a top-level paragraph would absorb it as plain text.
const start = '- Intro\n\n  Next';
const invalidations: [string, string, string][] = [
  ['- ~~~js\n  x\n  ~~', '~', 'x'],
  ['- Intro\n  ```js\n  x', '\n    ```', 'more'],
  ['- a\n- b\n\n  ', 'c', ' more'],
  [start, '\n  2. item', ' plus'],
  [start, '\n  ---', 'more'],
  [start, '\n  [ref]', '\n\n[ref]: /u'],
  [start, ' <a href="/">', 'www.example.com'],
  [start, '\t', 'x'],
  [start, '\u00a0', 'x'],
  ['- [x] Intro\n\n  Next', ' task', ' end'],
  [`[id]: /u\n\n${start}`, ' [id]', ' end'],
];
for (const [initial, delta, more] of invalidations) {
  const stream = createIncrementalLexer();
  const old = stream.write(initial);
  const before = stream.stats;
  const next = stream.write(delta);
  const { lexCalls, inlineCalls } = stream.stats;
  assert.ok(lexCalls + inlineCalls > before.lexCalls + before.inlineCalls, initial + delta);
  assert.deepStrictEqual(stream.write(more), marked.lexer(initial + delta + more));
  assert.deepStrictEqual(next, marked.lexer(initial + delta));
  assert.deepStrictEqual(old, marked.lexer(initial));
}
console.log(
  `Lean / bundled JS / Marked agree on ${String(projected)} list body prefixes. Checked ${String(fences)} fence extensions, ${String(paragraphs)} paragraph suffixes, ${String(gaps)} pending gaps, ${String(rejected)} short lines and ${String(invalidations.length)} grammar changes.`,
);
