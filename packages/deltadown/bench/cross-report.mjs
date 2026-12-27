// Recompute comparable medians from the measured pairs. Preserve mismatches.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { cases } from '../fixtures/cases.ts';
import { fingerprint } from './fingerprint.mjs';

const load = (id) => JSON.parse(readFileSync('results/' + id + '.json', 'utf8'));
const reports = { field: load('field'), extra: load('extra'), flowdown: load('flowdown'), projection: load('projection') };
const docs = cases();
const { node, cpu, marked } = reports.field.info;
for (const { info, output } of Object.values(reports)) {
  assert.deepEqual(info.fingerprint, fingerprint, 'Mismatched bundle or chunk sequence');
  assert.deepEqual([info.node, info.cpu, info.marked, info.rounds, info.warmups],
    [node, cpu, marked, 12, 4]);
  assert.deepEqual(Object.keys(output), docs.map((d) => d.id));
}
const controls = [
  ['Tokens', 'Duya, stock GFM', 'extra', 'tokens', 'duya'],
  ['Tokens', 'Svelte windowing', 'field', 'svelteTokens', 'svelte'],
  ['Tokens', 'OpenTUI snapshot', 'field', 'tokens', 'opentui'],
  ['HTML', 'HaarNess, shared cache', 'projection', 'shared', 'shared'],
  ['HTML', 'HaarNess, empty cache', 'projection', 'fresh', 'fresh'],
  ['HTML', 'Keryx', 'extra', 'html', 'keryx'],
  ['HTML', 'Lovia', 'field', 'html', 'lovia'],
  ['HTML', 'Svelte windowing + Marked', 'field', 'svelteHtml', 'svelte'],
  ['HTML', 'Flowdown engine', 'flowdown', 'native', 'flowdown'],
  ['HTML', 'Flowdown blocks + Marked', 'flowdown', 'stock', 'flowdownStock'],
];

function audit([kind, label, report, column, arm]) {
  const { output } = reports[report];
  const key = kind === 'Tokens' ? 'exact' : 'html';
  let exact = 0;
  const ratios = docs.map(({ id, chunks }) => {
    const row = output[id];
    const count = row.parity[arm][key];
    exact += count;
    assert.equal(row.parity.updates, chunks.length);
    assert.equal(row.parity.incremental[key], chunks.length);
    const { equivalent, stats, samples } = row[column];
    assert.equal(equivalent, count === chunks.length);
    for (const group of [samples[arm], samples.incremental]) {
      assert.equal(group.length, 12);
      assert.ok(group.every((r) => r.writes.length === chunks.length &&
        r.wall > 0 && Number.isFinite(r.wall)));
    }
    if (!equivalent) {
      assert.equal(stats.pairedSpeedup, undefined);
      return null;
    }
    const pairs = samples[arm].map((r, i) => {
      const candidate = samples.incremental[i];
      assert.equal(r.consumed, candidate.consumed);
      return r.wall / candidate.wall;
    }).sort((a, b) => a - b);
    const speed = (pairs[5] + pairs[6]) / 2;
    assert.equal(speed, stats.pairedSpeedup);
    return speed;
  });
  const eligible = ratios.filter((r) => r !== null);
  const wins = eligible.filter((r) => r > 1).length;
  return { label, kind, ratios, exact, wins, eligible };
}

const total = docs.reduce((s, doc) => s + doc.chunks.length, 0);
const checked = controls.map(audit);
const lines = [
  '# Full-source results by output contract', '',
  'Every update receives the complete source so far. A document qualifies only when every token graph including links, or every complete HTML string, matches stock Marked. Each speedup is the median of twelve paired control times divided by our time. Ratios below one favor the control. A dash excludes the entire document for that control.', '',
  'Node ' + node + ' · ' + cpu + ' · Marked ' + marked + ' · ' + total + ' synthetic prefixes. Natural GC is included. Full HTML includes counting UTF-8 bytes. These are separate timed pairs, so the ratios cannot rank the controls against one another.', '',
  '[HaarNess](../bench/baselines/projection.md) · [Duya and Keryx](../bench/baselines/extra.md) · [Flowdown](../bench/baselines/flowdown.md) · [Other controls](../bench/baselines/field.md) · [Append benchmarks](README.md)', '',
  'Native Flowdown and the local composition with Marked use different parsing and serialization rules. Their coverage is shown separately. The Duya adapter removes its CJK plugin for stock GFM. OpenTUI is its earlier Marked-based revision. HaarNess is measured with both an empty cache per stream and its usual shared cache across repetitions.', '',
  '| Output | Control | Exact prefixes | Eligible documents | Wins | Minimum |',
  '| --- | --- | ---: | ---: | ---: | ---: |',
];
const fmt = (v) => v === null ? '—' : v.toFixed(3) + '×';
for (const row of checked) {
  const n = row.eligible.length;
  lines.push('| ' + [row.kind, row.label, row.exact + '/' + total, n + '/' + docs.length,
    n ? row.wins + '/' + n : '—', n ? fmt(Math.min(...row.eligible)) : '—'].join(' | ') + ' |');
}
for (const kind of ['Tokens', 'HTML']) {
  const columns = checked.filter((c) => c.kind === kind);
  lines.push('', '## ' + kind, '', '| Document | ' + columns.map((c) => c.label).join(' | ') + ' |',
    '| --- |' + ' ---: |'.repeat(columns.length));
  docs.forEach(({ id }, i) => lines.push('| ' + id + ' | ' +
    columns.map(({ ratios }) => fmt(ratios[i])).join(' | ') + ' |'));
}
lines.push('', 'Raw samples and mismatch counts are in [field.json](field.json), [extra.json](extra.json) [flowdown.json](flowdown.json) and [projection.json](projection.json). Rebuild with `npm run bench:snapshots`. Recheck existing samples with `npm run bench:cross` after building the library.', '');
writeFileSync('results/cross-project.md', lines.join('\n'));
