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
    '# P7 compared with P6 and VectoJS', '',
    'Each fresh child process measures one implementation. Each of the six execution orders includes 16 warmups and 24 measured streams per input and implementation. For each order, divide the control median by the P7 median. The reported speedup is the median of these six ratios. Values above 1× favor P7. A dash excludes the control for that input if any token or link differs from stock Marked.', '',
    info.node + ' · ' + info.cpu + ' · Marked 18.1.2 · ' + prefixes + ' synthetic prefixes. The controls are [P6](https://github.com/himself65/marked-incremental/tree/33aed7c96eb19a724b24493b14f76c40082588ee) and [VectoJS main](../bench/baselines/vecto-hawk.md). The 15 suite inputs keep their original chunks. The additional cases target 48 UTF-16 units with seed 1978823. The two alternate splits repeat the same source with seed 1978824.', '',
    '[Driver](../bench/isolated.mjs) · [Samples](isolated-phase.json) · [Method and limits](../BENCHMARK.md#isolated-processes)', '',
    '| Input | Writes | Block calls P6 → P7 | vs P6 | Groups won | vs VectoJS | Groups won |',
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
  for (const { id, writes, p6, current } of counters) {
    lines.push('| ' + [id, writes, p6.lexCalls + ' → ' + current.lexCalls,
      compare(id, 'p6'), compare(id, 'vecto')].join(' | ') + ' |');
  }
  lines.push('', '## Task item reuse', '',
    'Each sample contains 80 tasks. The tight list uses single newlines, the loose list uses blank lines, and each nested item has a formatted child. Count equal items at the same index in consecutive Marked snapshots, then check whether the implementation reused that object. This counts opportunities across writes. Whole-source calls are a subset of block calls. A local scan or array copy still costs time.', '',
    '| Input | P7 full calls | Equal items | Reused by P7 | Reused by P6 | Reused by VectoJS |',
    '| --- | ---: | ---: | ---: | ---: | ---: |');
  for (const { id, identity, current } of counters) {
    if (identity) lines.push('| ' + [id, current.full, identity.equal, identity.current, identity.p6,
      mismatches[id].length ? '—' : identity.vecto].join(' | ') + ' |');
  }
  lines.push('', '## Mismatches that exclude an input', '');
  for (const [id, rows] of Object.entries(mismatches)) {
    if (!rows.length) continue;
    const label = rows.length === 1 ? 'write' : 'writes';
    lines.push('- VectoJS on `' + id + '` at ' + label + ' ' + rows.map((x) => x.index + 1).join(', '));
  }
  lines.push('', 'Rebuild with `npm run bench:isolated`. Recheck the saved samples and regenerate this report with `npm run bench:phase` after setting up the same controls.', '');
  writeFileSync('results/phase.md', lines.join('\n'));
}
