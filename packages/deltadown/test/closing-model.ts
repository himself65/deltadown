import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked, type Tokens, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

type Step = { chunk: number[]; source: number[] } & (
  | {
      kind: 'open' | 'pending' | 'stable';
      raw: number[];
      text: number[];
      gap: number[];
      rest: number[];
    }
  | { kind: 'delegate'; recovering: boolean }
);

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ClosingVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);

const decode = (units: number[]) => String.fromCharCode(...units);
const counts = { open: 0, pending: 0, stable: 0, delegate: 0, recovering: 0 };

function replay(steps: Step[], newline: string) {
  const stream = createIncrementalLexer();
  // Exercise both an isolated fence and a fence after a stable prefix.
  const prefix = newline === '\n' ? '' : 'Before\n\n';
  const index = prefix ? 2 : 0;
  const history: { actual: TokensList; expected: TokensList }[] = [];
  let source = '';
  let cached: Tokens.Code | undefined;
  for (const step of steps) {
    const chunk = ((source ? '' : prefix) + decode(step.chunk)).replaceAll('\n', newline);
    source += chunk;
    assert.equal(source.replaceAll('\r\n', '\n'), prefix + decode(step.source));
    const prior = stream.stats;
    const actual = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    if (prefix && history[0]) assert.strictEqual(actual[0], history[0].actual[0]);
    history.push({ actual, expected });
    counts[step.kind]++;
    if (step.kind === 'delegate') {
      // Reopening a fence has to re-read its entire raw, including the
      // delimiter that previously looked complete and any trailing LF.
      assert.equal(stream.stats.lexUnits - prior.lexUnits, step.source.length, source);
      assert.equal(stream.stats.fallback - prior.fallback, Number(step.recovering), source);
      if (step.recovering) {
        counts.recovering++;
        assert.equal(actual.links.x?.href, '/late');
      }
      continue;
    }
    assert.equal(stream.stats.lexCalls, prior.lexCalls, source);
    const code = tokenAt(actual, index, 'code');
    assert.equal(code.raw, decode(step.raw));
    assert.equal(code.text, decode(step.text));
    assert.equal(actual[index + 1]?.raw ?? '', decode(step.gap));
    assert.equal(actual[index + 2]?.raw ?? '', decode(step.rest));
    // A single LF produces a temporary clone. The next separator
    // restores the original code object with no LF after the run.
    if (step.kind !== 'open' && !code.raw.endsWith('\n')) {
      if (cached) assert.strictEqual(code, cached);
      cached = code;
    }
  }
  assert.deepStrictEqual(stream.end(), marked.lexer(source));
  stream.reset();
  for (const { actual, expected } of history) assert.deepStrictEqual(actual, expected);
}

const streams = vectors.trim().split('\n');
for (const line of streams) {
  const steps = JSON.parse(line) as Step[];
  replay(steps, '\n');
  replay(steps, '\r\n');
}
assert.equal(streams.length, 168);
assert.deepStrictEqual(counts, {
  open: 336,
  pending: 320,
  stable: 100,
  delegate: 236,
  recovering: 60,
});
const prefixes = counts.open + counts.pending + counts.stable + counts.delegate;
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes of ${String(counts.open)} closing fence streams, ` +
    `including ${String(counts.delegate)} delegations (${String(counts.recovering)} reference recoveries).`,
);
