import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';
import { hasPrefix } from '../src/snapshot.ts';

interface Step {
  op: 'write' | 'update' | 'reset';
  arg: string;
  retry: boolean;
  failed: boolean;
  unchanged: boolean;
  source: string;
  normalized: string;
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'RetryVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);

interface Prefix {
  pad: number;
  prior: number[];
  src: number[];
  appends: boolean;
}

function checkPrefix({ pad, prior, src, appends }: Prefix) {
  const prefix = 'a'.repeat(pad);
  const before = prefix + String.fromCharCode(...prior);
  const input = prefix + String.fromCharCode(...src);
  assert.equal(input.startsWith(before), appends);
  assert.equal(hasPrefix(input, before), appends);
  const stream = createIncrementalLexer();
  const html = createIncrementalLexer();
  const parser = new Marked(html.extension);
  const saved = stream.update(before);
  assert.equal(parser.parse(before), marked.parse(before));
  const rendered = html.end();
  const stats = stream.stats;
  assert.deepStrictEqual(stream.update(input), marked.lexer(input));
  assert.equal(parser.parse(input), marked.parse(input));
  if (input === before) {
    assert.strictEqual(stream.end(), saved);
    assert.strictEqual(html.end(), rendered);
    assert.deepStrictEqual(stream.stats, stats);
  }
  assert.deepStrictEqual(saved, marked.lexer(before));
  // A single open block has no cut to rewind to. Only an actual
  // extension of a nonempty input can leave two writes on the counter.
  assert.equal(stream.stats.writes, appends && before && input !== before ? 2 : Number(!!input));
  // An identical snapshot ending in CR must still absorb the next LF.
  assert.deepStrictEqual(stream.write('\n!'), marked.lexer(input + '\n!'));
  assert.equal(parser.parse(input + '\n!'), marked.parse(input + '\n!'));
}

// Isolate the fault to a single synchronous call. Record exactly what the
// block lexer received, even when a retry is itself interrupted.
function observe(step: Step, run: () => void) {
  const { lex, inlineTokens } = Lexer.prototype;
  const inputs: string[] = [];
  const error = new RangeError('injected lexer failure');
  Lexer.prototype.lex = function (src) {
    inputs.push(src);
    if (step.failed) throw error;
    return lex.call(this, src);
  };
  if (step.failed) {
    Lexer.prototype.inlineTokens = () => {
      throw error;
    };
  }
  try {
    if (step.failed) assert.throws(run, (thrown) => thrown === error, step.source);
    else run();
  } finally {
    Object.assign(Lexer.prototype, { lex, inlineTokens });
  }
  if (step.retry) assert.deepStrictEqual(inputs, [step.normalized], step.source);
  if (step.unchanged) assert.deepStrictEqual(inputs, [], step.source);
}

let failures = 0;
let retries = 0;
let unchanged = 0;
let successes = 0;

function replay(steps: Step[]) {
  const stream = createIncrementalLexer();
  const html = createIncrementalLexer();
  const parser = new Marked(html.extension);
  const history: { actual: TokensList; rendered: TokensList; reference: TokensList }[] = [];
  for (const step of steps) {
    const before = stream.end();
    const prior = html.end();
    assert.equal(step.normalized, step.source.replace(/\r\n?/g, '\n'));
    const reference = marked.lexer(step.source);
    const expected = marked.parse(step.source);
    observe(step, () => {
      if (step.op === 'reset') stream.reset();
      else assert.deepStrictEqual(stream[step.op](step.arg), reference, step.source);
    });
    observe(step, () => {
      if (step.op === 'reset') html.reset();
      else assert.equal(parser.parse(step.source), expected, step.source);
    });
    if (step.retry) retries++;
    if (step.unchanged) {
      assert.strictEqual(stream.end(), before);
      assert.strictEqual(html.end(), prior);
      unchanged++;
    }
    if (step.failed) {
      assert.strictEqual(stream.end(), before);
      assert.strictEqual(html.end(), prior);
      failures++;
      continue;
    }
    assert.deepStrictEqual(stream.end(), reference);
    assert.deepStrictEqual(html.end(), reference);
    history.push({ actual: stream.end(), rendered: html.end(), reference });
    successes++;
  }
  stream.reset();
  html.reset();
  for (const { actual, rendered, reference } of history) {
    assert.deepStrictEqual(actual, reference);
    assert.deepStrictEqual(rendered, reference);
  }
}

const rows = vectors.trim().split('\n');
let prefixes = 0;
for (const row of rows) {
  const example = JSON.parse(row) as Step[] | Prefix;
  if (Array.isArray(example)) replay(example);
  else {
    checkPrefix(example);
    prefixes++;
  }
}
assert.equal(prefixes, 40);
assert.equal(rows.length - prefixes, 84);
assert.equal(failures, 120);
assert.equal(retries, 96);
assert.equal(unchanged, 12);
assert.equal(successes, 324);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefix checks and ${String(rows.length - prefixes)} recovery streams with ${String(failures)} injected failures, ` +
    `${String(retries)} full retries, ${String(unchanged)} healthy repeats and ${String(successes)} successful operations per API.`,
);
