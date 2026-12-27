import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  first: string;
  steps: {
    chunk: string;
    raw: string | null;
    text: string | null;
    pending: boolean | null;
  }[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'HtmlGapVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);

let prefixes = 0;
let delegated = 0;
function replay({ first, steps }: Example) {
  const stream = createIncrementalLexer();
  const history: [TokensList, TokensList][] = [];
  let source = '';
  function write(chunk: string) {
    source += chunk;
    const actual = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    history.push([actual, expected]);
    prefixes++;
    return actual;
  }

  const initial = tokenAt(write(first), 0, 'html');
  assert.equal(initial.raw, first.replace(/\r\n?/g, '\n'));
  assert.equal(initial.raw, initial.text);
  for (const step of steps) {
    const prior = stream.stats;
    const current = write(step.chunk);
    const normalized = source.replace(/\r\n?/g, '\n');
    if (step.raw === null) {
      delegated++;
      assert.equal(stream.stats.lexUnits - prior.lexUnits, normalized.length, source);
      tokenAt(current, 1, 'space');
      continue;
    }

    assert.equal(stream.stats.lexCalls, prior.lexCalls, source);
    assert.equal(current.length, 1);
    const html = tokenAt(current, 0, 'html');
    assert.equal(html.raw, step.raw);
    assert.equal(html.text, step.text);
    assert.equal(html.raw, normalized);
    assert.equal(/\n[ \t]*$/.test(normalized), step.pending);
  }
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
}

const rows = vectors.trim().split('\n');
for (const row of rows) replay(JSON.parse(row) as Parameters<typeof replay>[0]);
assert.deepStrictEqual([rows.length, prefixes, delegated], [127, 654, 126]);
console.log(
  'Lean / bundled JS / Marked agree on 654 prefixes of 127 type-6 and type-7 HTML streams, including 126 blank lines.',
);

// Bare names can grow. With a bare LF Marked consumes that LF in
// the opener. A type-7 tag can cease to be a block on the same line.
const guards: [string, string][] = [
  ['<div', 'ide> text'],
  ['</table', 'x> text'],
  ['<div\n', '\nx'],
  ['  </P\n', '\nmore'],
  ['<span>', ' text'],
  ['<h7>', ' text'],
  ['<think>  ', ' text'],
  ['</a\n>', ' text'],
  ['<think x="y">', ' continued'],
];
for (const [initial, delta] of guards) {
  const stream = createIncrementalLexer();
  const prior = stream.write(initial);
  const calls = stream.stats.lexCalls;
  assert.deepStrictEqual(stream.write(delta), marked.lexer(initial + delta));
  assert.ok(stream.stats.lexCalls > calls, initial);
  assert.deepStrictEqual(prior, marked.lexer(initial));
}

// A late label can absorb an apparent HTML block across a blank line.
const stream = createIncrementalLexer();
let source = '';
for (const chunk of ['[caption\n\n<div>', '\nline', ']', ': /link']) {
  source += chunk;
  assert.deepStrictEqual(stream.write(chunk), marked.lexer(source), source);
}
