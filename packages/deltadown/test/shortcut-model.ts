import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { isDeepStrictEqual as same } from 'node:util';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  key: string;
  inputs: string[];
  steps: { chunk: string; tokens: unknown[][] }[];
}
interface Rejected {
  key: string;
  reject: string;
}

let prefixes = 0;
let jobs = 0;
let updates = 0;
let retained = 0;
let delegated = 0;

function session(newline: string) {
  const stream = createIncrementalLexer();
  const parser = new Marked(createIncrementalLexer().extension);
  const history: [TokensList, TokensList][] = [];
  let source = '';
  function write(chunk: string) {
    const delta = chunk.replaceAll('\n', newline);
    source += delta;
    const current = stream.write(delta);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(current, expected, source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([current, expected]);
    prefixes++;
    return current;
  }
  function check() {
    assert.deepStrictEqual(stream.end(), marked.lexer(source));
    for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
  }
  return { stream, write, check };
}

function replay({ steps, inputs, key }: Example, newline: string) {
  const { stream, write, check } = session(newline);
  let prior: TokensList | undefined;
  for (const step of steps) {
    const stats = stream.stats;
    const current = write(step.chunk);
    if (prior) {
      // A full block replay also reports zero direct inline calls.
      assert.equal(stream.stats.rebindings - stats.rebindings, 1, key);
      assert.equal(stream.stats.full, stats.full, key);
      assert.equal(stream.stats.inlineCalls, stats.inlineCalls, key);
      assert.equal(stream.stats.inlineUnits, stats.inlineUnits, key);
      updates++;
    }
    for (const [i, text] of inputs.entries()) {
      const block = tokenAt(current, i * 2, 'paragraph');
      assert.equal(block.text, text);
      assert.deepStrictEqual(block.tokens, step.tokens[i], text);
      jobs++;
      // A new empty title changes the dictionary but still renders a null link title.
      if (prior && same(prior[i * 2], block)) {
        assert.strictEqual(prior[i * 2], block, text);
        retained++;
      }
    }
    prior = current;
  }
  check();
}

function fallback(text: string, key: string, newline: string) {
  const { stream, write, check } = session(newline);
  write(`${text}\n\n[${key}]`);
  const prior = stream.stats;
  write(': /fallback');
  assert.equal(stream.stats.rebindings - prior.rebindings, 1, text);
  assert.equal(stream.stats.full, prior.full, text);
  assert.equal(stream.stats.inlineCalls - prior.inlineCalls, 1, text);
  delegated++;
  write(' "title"');
  write('x');
  check();
}

const lines = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ShortcutVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');
for (const newline of ['\n', '\r\n']) {
  for (const line of lines) {
    const row = JSON.parse(line) as Example | Rejected;
    if ('reject' in row) fallback(row.reject, row.key, newline);
    else replay(row, newline);
  }
  for (const text of ['# [x], example', '- [x], example', 'H | L\n-| -\na | [x], example']) {
    fallback(text, 'x', newline);
  }
}
assert.equal(lines.length, 28);
assert.equal(updates, 128);
assert.equal(jobs, 1008);
assert.equal(prefixes, 328);
assert.equal(retained, 320);
assert.equal(delegated, 46);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes and ${String(jobs)} shortcut jobs. Checked ${String(updates)} rebindings without direct inline calls, ${String(retained)} retained paragraphs and ${String(delegated)} delegated jobs.`,
);
