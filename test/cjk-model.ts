import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { Marked, marked, type TokensList } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

interface Example {
  token: string;
  raw: string;
  start: number[];
  accepted: boolean;
  pending: number[];
}

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'CjkVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

let prefixes = 0;
let held = 0;

function session() {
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
    const p = actual[0];
    assert.ok(p?.type === 'paragraph' && p.tokens, source);
    return p.tokens;
  }
  function check() {
    assert.deepStrictEqual(stream.end(), marked.lexer(source));
    for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
  }
  return { stream, write, check };
}

for (const row of rows) {
  const example: Example = JSON.parse(row);
  const start = String.fromCharCode(...example.start);
  // Both continuations force a direct Marked job. Its input length
  // distinguishes an actual cut from an equivalent full paragraph pass.
  for (const append of ['name@example.org', 'www.example.org/path']) {
    const { stream, write, check } = session();
    const previous = write(start);
    assert.equal(previous[1]?.type, example.token, start);
    assert.equal(previous[1]?.raw, example.raw, start);
    const before = stream.stats;
    const next = write(append);
    const after = stream.stats;
    const units = after.lexUnits - before.lexUnits + after.inlineUnits - before.inlineUnits;
    assert.equal(units, example.pending.length + append.length, start);
    if (example.accepted) {
      assert.equal(after.lexCalls, before.lexCalls);
      assert.strictEqual(next[1], previous[1], start);
      held++;
    }
    check();
  }
}

// A second cut is relative to the first pending suffix. A link starting
// in either suffix must be recognized from the current snapshot.
{
  const { stream, write, check } = session();
  const first = write('前**重**日');
  const second = write('~~次~~한');
  assert.strictEqual(first[1], second[1]);
  const before = stream.stats;
  const last = write('a@example.org');
  assert.strictEqual(second[1], last[1]);
  assert.strictEqual(second[3], last[3]);
  assert.equal(stream.stats.inlineUnits - before.inlineUnits, '한a@example.org'.length);
  check();
}

// Non-ASCII text may occur inside an existing URL. Keep the whole
// autolink live, including a path that looks like emphasis.
{
  const { write, check } = session();
  const before = write('前www.example.org/**重**中');
  assert.equal(before[1]?.type, 'link');
  const next = write('文');
  assert.equal(next[1]?.raw, 'www.example.org/**重**中文');
  check();
}
assert.equal(rows.length, 144);
assert.equal(prefixes, 581);
assert.equal(held, 140);
console.log(
  `Lean / bundled JS / Marked agree on ${prefixes} CJK prefixes, including ${held} retained spans.`,
);
