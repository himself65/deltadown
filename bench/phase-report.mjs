import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { fingerprint } from './fingerprint.mjs';

export function phaseReport({ counters, scheduleHash, mismatches, median, prefixes }) {
  const path = 'results/isolated-phase.json';
  const recorded = JSON.parse(readFileSync(path, 'utf8'));
  const { info, runs, summary } = recorded;
  assert.deepEqual(info.fingerprint, fingerprint);
  assert.equal(info.scheduleHash, scheduleHash);
  assert.equal(info.prefixes, prefixes);
  assert.equal(info.rounds, 24);
  assert.equal(info.warmups, 16);
  assert.deepEqual(recorded.counters, JSON.parse(JSON.stringify(counters)));
  assert.deepEqual(recorded.mismatches, mismatches);
  assert.equal(runs.length, 6);
  assert.equal(new Set(runs.map((r) => r.order.join())).size, 6);

  const lines = [
    '# P4 compared with P3 and VectoJS', '',
    'Each fresh child measures a single implementation. All six orders run, each with 16 warmups and 24 measured streams per document. For each group, divide the control median by the current median. The reported speedup is the median of these six ratios. Above 1× favors P4. A dash excludes a control with any token or link mismatch.', '',
    info.node + ' · ' + info.cpu + ' · Marked 18.1.2 · ' + prefixes + ' synthetic prefixes. The controls are [P3](https://github.com/himself65/marked-incremental/tree/722d2873200977c380f9601277b58724ae8341fa) and [VectoJS main](../bench/baselines/vecto-hawk.md). The 15 suite inputs keep their original chunks. The additional cases target 48 UTF-16 units with seed 1978823. The two alternate splits repeat the same source with seed 1978824.', '',
    '[Driver](../bench/isolated.mjs) · [Samples](isolated-phase.json) · [Method and limits](../BENCHMARK.md#isolated-processes)', '',
    '| Input | Writes | Block calls P3 → P4 | vs P3 | Groups won | vs VectoJS | Groups won |',
    '| --- | ---: | ---: | ---: | ---: | ---: | ---: |',
  ];
  function compare(id, arm) {
    if (arm === 'vecto' && mismatches[id].length) {
      assert.equal(summary[id][arm], undefined);
      return '— | —';
    }
    const ratios = runs.map(({ samples }) => {
      const a = samples.current;
      const b = samples[arm];
      assert.equal(a.consumed[id], b.consumed[id]);
      for (const sample of [a, b]) {
        assert.equal(sample.times[id].length, info.rounds);
        assert.ok(sample.times[id].every((x) => Number.isFinite(x) && x > 0));
      }
      return median(b.times[id]) / median(a.times[id]);
    });
    const speed = median(ratios);
    assert.deepEqual(summary[id][arm], { median: speed, ratios });
    return speed.toFixed(3) + '× | ' + ratios.filter((x) => x > 1).length + '/6';
  }
  for (const { id, writes, p3, current } of counters) {
    lines.push('| ' + [id, writes, p3.lexCalls + ' → ' + current.lexCalls,
      compare(id, 'p3'), compare(id, 'vecto')].join(' | ') + ' |');
  }
  lines.push('', '## Task item reuse', '',
    'Each sample contains 80 tasks. The tight list uses single newlines, the loose list uses blank lines, and each nested item has a formatted child. Count equal items at the same index in consecutive Marked snapshots, then check whether the implementation reused that object. This counts opportunities across writes. Whole-source calls are a subset of block calls. A local scan or array copy still costs time.', '',
    '| Input | P4 full calls | Equal items | Reused by P4 | Reused by P3 | Reused by VectoJS |',
    '| --- | ---: | ---: | ---: | ---: | ---: |');
  for (const { id, identity, current } of counters) {
    if (identity) lines.push('| ' + [id, current.full, identity.equal, identity.current, identity.p3,
      mismatches[id].length ? '—' : identity.vecto].join(' | ') + ' |');
  }
  lines.push('', '## Excluded updates', '');
  for (const [id, rows] of Object.entries(mismatches)) {
    if (rows.length) lines.push('- VectoJS on ' + id + ', writes ' + rows.map((x) => x.index + 1).join(', '));
  }
  lines.push('', 'Rebuild with `npm run bench:isolated`. Recheck the saved samples and regenerate this report with `npm run bench:phase` after setting up the same controls.', '');
  writeFileSync('results/phase.md', lines.join('\n'));
}
