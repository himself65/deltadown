import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';

interface Example {
  token: string;
  raw: string;
  start: number[];
  original: boolean;
  accepted: boolean;
  settled: boolean;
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
let extra = 0;
let rejected = 0;
let original = 0;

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
  const example = JSON.parse(row) as Example;
  const start = String.fromCharCode(...example.start);
  if (example.original) original++;
  if (example.accepted) assert.ok(example.settled, start);
  // Both continuations force a direct Marked job. Its input length
  // distinguishes an actual cut from an equivalent full paragraph pass.
  for (const append of ['name@example.org', 'www.example.org/path']) {
    const { stream, write, check } = session();
    const previous = write(start);
    assert.equal(previous[1]?.type, example.token, start);
    assert.equal(previous[1].raw, example.raw, start);
    const before = stream.stats;
    const next = write(append);
    const after = stream.stats;
    const units = after.lexUnits - before.lexUnits + after.inlineUnits - before.inlineUnits;
    assert.equal(units, example.pending.length + append.length, start);
    if (example.settled) {
      assert.equal(after.lexCalls, before.lexCalls, start);
      assert.equal(after.inlineCalls - before.inlineCalls, 1, start);
      assert.strictEqual(next[1], previous[1], start);
      if (example.original && example.accepted) held++;
      else extra++;
    } else {
      assert.equal(units, start.length + append.length, start);
      rejected++;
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
  const before = write('前 www.example.org/**重**中');
  assert.equal(before[1]?.type, 'link');
  const next = write('文');
  assert.equal(next[1]?.raw, 'www.example.org/**重**中文');
  check();
}
// A split surrogate cannot settle the span until its low unit arrives.
// Once the emoji is observed, the LF itself can join the literal head.
for (const separator of ['', '\n', '\r\n']) {
  const { stream, write, check } = session();
  const fixed = '前**重**' + separator;
  const first = write(fixed + '\ud83d');
  const before = stream.stats;
  const full = write('\udca1');
  const after = stream.stats;
  assert.equal(after.inlineUnits - before.inlineUnits, fixed.replace('\r\n', '\n').length + 2);
  assert.notStrictEqual(first[1], full[1]);
  const last = write('name@example.org');
  assert.equal(stream.stats.lexCalls, after.lexCalls);
  assert.equal(stream.stats.inlineUnits - after.inlineUnits, '💡name@example.org'.length);
  assert.strictEqual(last[1], full[1]);
  check();
}
assert.equal(original, 144);
assert.equal(held, 140);
assert.equal(rows.length, 184);
assert.equal(prefixes, 750);
assert.equal(extra, 144);
assert.equal(rejected, 84);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes, including ${String(held)} original ` +
    `CJK cuts, ${String(extra)} other retained spans and ${String(rejected)} full replays.`,
);
