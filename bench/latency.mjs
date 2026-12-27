// Locate the writes in the measured tail without retiming or excluding any samples.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { marked } from 'marked';
import { isDeepStrictEqual } from 'node:util';
import { createIncrementalLexer } from 'marked-incremental';
import { cases } from '../fixtures/cases.ts';
import { fingerprint } from './fingerprint.mjs';

const { info, samples } = JSON.parse(readFileSync('results/timing.json', 'utf8'));
assert.deepEqual(info.fingerprint, fingerprint);
const id = 'mixed-gfm';
const { chunks } = cases().find((doc) => doc.id === id);
const { runs } = samples[id];
const stream = createIncrementalLexer();
let source = '';
let previous = 'start';
const positions = chunks.map((part, i) => {
  const before = stream.stats;
  const token = stream.write(part);
  assert.ok(isDeepStrictEqual(token, marked.lexer(source += part)));
  const last = token.at(-1)?.type;
  const row = { number: i + 1, offset: source.length, previous, last,
    calls: stream.stats.lexCalls - before.lexCalls, units: stream.stats.lexUnits - before.lexUnits };
  previous = last;
  return row;
});
const lines = [
  '# Mixed Markdown write latency', '',
  '[Source chunks](../fixtures/cases.ts) · [Raw timings](timing.json) · [Analysis](../bench/latency.mjs)', '',
  'Each arm has its own pooled p95 across all ' + info.rounds + ' measured streams. The tables show the eight positions with the most writes at or above that threshold. Ties favor earlier positions. ' +
    'Medians include every round at the given position. Offsets count UTF-16 units after each update. Token types show the last block before and after the update. ' +
    'The candidate block counters come from one separate untimed replay. Concentration at a position does not identify how much time belongs to each operation.', '',
];
for (const [key, name] of [['incremental', 'marked-incremental'], ['vecto-main', 'VectoJS main']]) {
  const series = runs[key];
  assert.equal(series.length, info.rounds);
  for (const { writes } of series) assert.equal(writes.length, positions.length);
  const values = series.flatMap((s) => s.writes).sort((a, b) => a - b);
  const cutoff = values[Math.ceil(values.length * 0.95) - 1];
  const rows = positions.map((p, i) => {
    const times = series.map((s) => s.writes[i]).sort((a, b) => a - b);
    const mid = times.length >> 1;
    return { ...p, count: times.filter((x) => x >= cutoff).length, median: (times[mid - 1] + times[mid]) / 2 };
  }).sort((a, b) => b.count - a.count);
  const candidate = key === 'incremental';
  lines.push('## ' + name, '',
    'Pooled p95 was ' + (1000 * cutoff).toFixed(2) + ' µs. Of ' + values.length + ' writes, ' +
      rows.reduce((n, r) => n + r.count, 0) + ' reached that threshold.', '',
    '| Write | Offset | Last block | Median µs | At or above p95 |' + (candidate ? ' Block calls | Units |' : ''),
    '| ---: | ---: | --- | ---: | ---: |' + (candidate ? ' ---: | ---: |' : ''));
  for (const r of rows.slice(0, 8)) {
    const fields = [r.number, r.offset, r.previous + ' → ' + r.last, (1000 * r.median).toFixed(2), r.count];
    if (candidate) fields.push(r.calls, r.units);
    lines.push('| ' + fields.join(' | ') + ' |');
  }
  lines.push('');
}
writeFileSync('results/latency.md', lines.join('\n'));
