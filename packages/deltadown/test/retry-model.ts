import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';
import { hasPrefix } from '../src/snapshot.ts';
import { type Calls, engines } from './engines.ts';

interface Step {
  op: 'write' | 'update' | 'reset';
  arg: string;
  retry: boolean;
  failed: boolean;
  unchanged: boolean;
  source: string;
  normalized: string;
  /** The text that `end()` is about after this step. */
  shown: string;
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

/** After each step `end()` has to give what Marked reads in the text that Lean names. */
function replay(steps: Step[], stream: () => Calls, parser?: Marked) {
  const history: { actual: TokensList; reference: TokensList }[] = [];
  let source = '';
  for (const step of steps) {
    const { write, update, reset, end } = stream();
    const before = end();
    assert.equal(step.normalized, step.source.replace(/\r\n?/g, '\n'));
    const expected = parser ? marked.parse(step.source) : marked.lexer(step.source);
    observe(step, () => {
      if (step.op === 'reset') reset();
      else {
        const next = step.op === 'write' ? write : update;
        const actual = parser ? parser.parse(step.source) : next(step.arg);
        assert.deepStrictEqual(actual, expected, step.source);
      }
    });
    const [actual, reference] = [end(), marked.lexer(step.shown)];
    assert.deepStrictEqual(actual, reference, step.source);
    // An error leaves the last snapshot as it is, except if the step replaces the text.
    const kept = step.failed ? step.source.startsWith(source) : step.unchanged;
    if (kept) assert.strictEqual(actual, before, step.source);
    history.push({ actual, reference });
    ({ source } = step);
  }
  stream().reset();
  for (const { actual, reference } of history) assert.deepStrictEqual(actual, reference);
}

const examples = vectors
  .trim()
  .split('\n')
  .map((row) => JSON.parse(row) as Step[] | Prefix);
const prefixes = examples.flatMap((example) => (Array.isArray(example) ? [] : [example]));
const streams = examples.filter((example) => Array.isArray(example));
for (const prefix of prefixes) checkPrefix(prefix);
for (const steps of streams) {
  const { fast, small } = engines(0);
  replay(steps, fast);
  replay(steps, small);
  for (let change = 0; change <= steps.length; change++) replay(steps, engines(change).both);
  const html = createIncrementalLexer();
  const stats = () => html.stats;
  replay(steps, () => ({ ...html, stats }), new Marked(html.extension));
}
const steps = streams.flat();
const count = (...flags: ('failed' | 'retry' | 'unchanged')[]) =>
  steps.filter((step) => flags.every((flag) => step[flag])).length;
const empty = steps.filter(({ failed, shown }) => failed && !shown).length;
assert.deepStrictEqual(
  [prefixes.length, streams.length, count('failed'), count('retry'), count('unchanged'), empty],
  [40, 156, 252, 180, 12, 132],
);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes.length)} prefix checks and ` +
    `${String(streams.length)} recovery streams with ${String(count('failed'))} injected failures, ` +
    `${String(empty)} of them without a snapshot to keep, ${String(count('retry'))} full retries and ` +
    `${String(count('unchanged'))} healthy repeats.`,
);
