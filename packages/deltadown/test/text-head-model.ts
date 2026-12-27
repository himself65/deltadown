import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  first: string;
  steps: { chunk: string; units: number; spans: unknown[] }[];
}

let prefixes = 0;
let resumes = 0;
let retained = 0;
let absent = 0;

function replay(newline: string) {
  const stream = createIncrementalLexer();
  const rendered = createIncrementalLexer();
  const parser = new Marked(rendered.extension);
  const history: [TokensList, TokensList, TokensList][] = [];
  let source = '';
  function write(chunk: string) {
    const delta = chunk.replaceAll('\n', newline);
    source += delta;
    const actual = stream.write(delta);
    const expected = marked.lexer(source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([actual, rendered.end(), expected]);
    for (const [prior, parsed, stock] of history) {
      assert.deepStrictEqual(prior, stock, source);
      assert.deepStrictEqual(parsed, stock, source);
    }
    prefixes++;
    return actual;
  }
  return { write, stream };
}

function check({ first, steps }: Example, newline: string) {
  const { write, stream } = replay(newline);
  let prior = tokenAt(write(first), 0, 'paragraph').tokens;
  for (const { chunk, units, spans } of steps) {
    const before = stream.stats;
    const block = tokenAt(write(chunk), 0, 'paragraph');
    const current = block.tokens;
    // Every suffix has syntax that forces one measured inline call.
    assert.equal(stream.stats.lexCalls, before.lexCalls, block.raw);
    assert.equal(stream.stats.inlineCalls - before.inlineCalls, 1, block.raw);
    assert.equal(stream.stats.inlineUnits - before.inlineUnits, units, block.raw);
    const last = tokenAt(prior, -1, 'text');
    assert.ok(units < last.raw.length + chunk.length, block.raw);
    const kept = prior.length - 1;
    for (let i = 0; i < kept; i++) {
      assert.strictEqual(current[i], prior[i], block.raw);
      retained++;
    }
    const tail = current.slice(kept);
    assert.deepStrictEqual(
      tail.map((token) => (token.type === 'text' ? token : { type: token.type, raw: token.raw })),
      spans,
      block.raw,
    );
    if (!('escaped' in last)) {
      assert.ok(!('escaped' in tokenAt(tail, 0, 'text')), block.raw);
      absent++;
    }
    prior = current;
    resumes++;
  }
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TextHeadVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);
const rows = vectors.trim().split('\n');
for (const row of rows) {
  const example = JSON.parse(row) as Example;
  check(example, '\n');
  check(example, '\r\n');
}
const modeled = prefixes;
assert.equal(rows.length, 19);
assert.equal(resumes, 76);
assert.equal(absent, 12);

// Revisit an earlier delimiter, an uncertain break or the entire paragraph.
for (const chunks of [
  ['**Bold** a & b', ' &#65;', ' more'],
  ['**Bold** a &', '#65;', ' &#66;'],
  ['**Bold** a _word more', '_'],
  ['**Bold** a [word more', '](/target)'],
  ['**Bold** a `word more', '`'],
  ['**Bold** a  ', '\r', '\n  ', 'after'],
  ['**Bold** a\n   ', 'word_name', '\n---'],
  ['**Bold** a b', ' and c_d', '\n:-', '\nrow'],
  ['[x] a b', ' next_id', '\n\n[x]: /late'],
  ['**Bold** 𝔸_word more', '_'],
]) {
  const { write } = replay('\n');
  for (const chunk of chunks) write(chunk);
}
console.log(
  `Lean / bundled JS / Marked agree on ${String(modeled)} prefixes with ${String(resumes)} resumed tails, ` +
    `${String(retained)} retained spans and ${String(absent)} absent escaped fields. ` +
    `JS / Marked agree on ${String(prefixes - modeled)} extra prefixes.`,
);
