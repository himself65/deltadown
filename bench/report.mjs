import { fingerprint } from './fingerprint.mjs';
import { readFileSync, writeFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { cases, originalCases } from '../fixtures/cases.ts';

const read = (name) => JSON.parse(readFileSync('results/' + name + '.json', 'utf8'));
const { samples, info } = read('timing');
const audit = read('audit');
assert.deepEqual(info.fingerprint, fingerprint);
const memory = read('memory');
const names = Object.keys(Object.values(samples)[0].runs);
const median = (a) => {
  const s = a.toSorted((x, y) => x - y);
  return (s[Math.floor((a.length - 1) / 2)] + s[Math.floor(a.length / 2)]) / 2;
};
const p95 = (a) => a.toSorted((x, y) => x - y)[Math.ceil(a.length * 0.95) - 1];
const ratio = (a, b) => (b ? a + '/' + b : '—');
const summary = {};
const ids = cases().map((x) => x.id);
for (const id of ids) {
  summary[id] = {};
  assert.deepEqual(audit[id].incremental.fingerprint, fingerprint);
  assert.deepEqual(memory[id]?.incremental?.fingerprint, fingerprint,
    'Mismatched memory sample for ' + id + '. Rerun bench:memory on this build.');
  const { runs, updates } = samples[id];
  for (const arm of ['incremental', 'previous', 'full', 'vecto', 'vecto-main']) {
    assert.equal(audit[id][arm].exact, updates, arm + ' failed on ' + id);
  }
  for (const name of names) {
    const group = runs[name];
    assert.equal(group.length, info.rounds);
    assert.ok(group.every((r) => r.writes.length === updates));
    const speedup = group.map((r, i) => r.wall / runs.incremental[i].wall);
    summary[id][name] = {
      wall: median(group.map((t) => t.wall)),
      cpu: median(group.map((t) => t.cpu)),
      p95: p95(group.flatMap((t) => t.writes)),
      close: median(group.map((t) => t.end)),
      pairedSpeedup: median(speedup),
      wins: speedup.filter((v) => v > 1).length,
    };
  }
}
const lines = [];
function table(header, rows) {
  const row = (cells) => '| ' + cells.join(' | ') + ' |';
  lines.push(row(header), row(header.map((_, i) => (i ? '---:' : '---'))), ...rows.map(row), '');
}
lines.push(
  '# Incremental Marked benchmark',
  '',
  'Node ' +
    info.version +
    ' on ' +
    info.cpu +
    ', ' +
    info.os +
    ' ' +
    info.arch +
    '. Stock Marked 18.1.2, ' +
    info.rounds +
    ' measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.',
  '',
  '[Mixed Markdown and chunk-size analysis](../BENCHMARK.md#mixed-markdown) · [P7 vs P6](phase.md) · [Full-source controls](cross-project.md) · [Public READMEs](readmes.md) · [19 additional packages](unseen.md) · [14 other documents](other-docs.md) · [Other output contracts](grammars.md) · [WebAgent adapter](webagent.md) · [MangoStudio](mango.md) · [Iris](iris.md) · [Retained heap](retained.md)',
  '',
  '## Matched full-token comparisons',
  '',
  'Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the pre-optimization build](https://github.com/himself65/marked-incremental/commit/bc84fdff0a9c0bed57b880753447e4c622f13448). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.',
  '',
);
const original = new Set(originalCases().map((c) => c.id));
for (const first of [true, false]) {
  lines.push(
    first ? '### Original workloads' : '### Additional rail workloads',
    '',
  );
  table(
    [
      'Input',
      'Bytes',
      'Writes',
      'Incremental',
      'Previous',
      'Full',
      'Vecto PR',
      'Vecto main',
      'vs previous',
      'vs full',
      'vs PR',
      'vs main',
      'Wins vs main',
    ],
    ids
      .filter((id) => original.has(id) === first)
      .map((id) => {
        const s = summary[id],
          m = s['vecto-main'];
        return [
          id,
          samples[id].bytes,
          samples[id].updates,
          ...['incremental', 'previous', 'full', 'vecto', 'vecto-main'].map((n) =>
            s[n].wall.toFixed(3),
          ),
          ...['previous', 'full', 'vecto', 'vecto-main'].map(
            (n) => s[n].pairedSpeedup.toFixed(2) + '×',
          ),
          ratio(m.wins, info.rounds),
        ];
      }),
  );
}
const { rounds, output, fingerprint: htmlFingerprint } = read('html');
assert.deepEqual(htmlFingerprint, fingerprint);
const htmlSummary = {};
lines.push(
  '## Full HTML through parse()',
  '',
  'The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran ' +
    rounds +
    ' measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.',
  '',
);
table(
  [
    'Input',
    'Verified prefixes',
    'Stock ms',
    'Previous ms',
    'Current ms',
    'vs stock',
    'vs previous',
    'Wins vs stock',
    'Wins vs previous',
    'Current p95 µs',
  ],
  ids.map((id) => {
    const { updates, group } = output[id];
    assert.equal(updates, samples[id].updates);
    const rows = (htmlSummary[id] = {});
    for (const name of ['stock', 'previous', 'incremental']) {
      const runs = group[name];
      assert.equal(runs.length, rounds);
      assert.ok(runs.every((r) => r.writes.length === updates));
      const speeds = runs.map((trial, i) => trial.wall / group.incremental[i].wall);
      rows[name] = {
        wall: median(runs.map((r) => r.wall)),
        cpu: median(runs.map((r) => r.cpu)),
        p95: p95(runs.flatMap((r) => r.writes)),
        pairedSpeedup: median(speeds),
        wins: speeds.filter((x) => x > 1).length,
      };
    }
    return [
      id,
      updates,
      ...Object.values(rows).map((x) => x.wall.toFixed(3)),
      ...[rows.stock, rows.previous].map((r) => r.pairedSpeedup.toFixed(2) + '×'),
      ratio(rows.stock.wins, rounds),
      ratio(rows.previous.wins, rounds),
      (1000 * rows.incremental.p95).toFixed(2),
    ];
  }),
);
lines.push('[Raw HTML timings](html.json) · [HTML metrics](html-summary.json)', '');
writeFileSync('results/html-summary.json', JSON.stringify(htmlSummary, null, 2) + '\n');
lines.push(
  '## Prefix agreement and reuse',
  '',
  'Full checks include the array metadata. Payload compares only array elements. Links compares the link dictionary. End compares the final payload after an explicit close where available. Raw split checks use a fresh splitter as their own reference.',
  '',
);
const count = ids.reduce((sum, k) => sum + samples[k].updates, 0);
table(
  ['Arm', 'Full checks', 'Payload', 'Links', 'End payload', 'Full inputs', 'Lexer units'],
  names.map((name) => {
    const a = ids.map((k) => audit[k][name]);
    const sum = (field) =>
      a[0][field] == null ? null : a.reduce((s, r) => s + Number(r[field]), 0);
    if (name === 'split')
      return [name, '—', ratio(sum('rawExact'), count) + ' raw', '—', '—', '—', '—'];
    return [
      name,
      ...['exact', 'payload', 'links'].map((f) => ratio(sum(f), count)),
      ratio(sum('finalPayload'), ids.length),
      sum('fullInputs') ?? '—',
      sum('lexUnits') ?? '—',
    ];
  }),
);
lines.push(
  'For incremental, the numerator is the number of identical object references on consecutive writes. The denominator counts deeply equal reference blocks or rows at the same position. Inline identity is measured within changing paragraphs at the same array position. Spaces are excluded. Full inputs count writes that sent the entire raw or newline-normalized prefix to Marked. Lexer units include direct inline suffixes and table-cell calls, table recognition probes and block inputs for this library. Recoveries revisit document-wide references. Rebindings preserve the stable block structure during a recovery. Plain and formatted jobs count simple single-line inputs completed locally while Marked drains its inline queue. The local scanner can revisit text even when Marked input is zero. Wall and CPU times include those scans.',
  '',
);
table(
  [
    'Input',
    'Blocks',
    'Rows',
    'Inline spans',
    'Full inputs',
    'Recoveries',
    'Rebindings',
    'Table updates',
    'Literal updates',
    'Plain groups',
    'Plain jobs',
    'Formatted jobs',
    'Inline calls',
    'Inline units',
    'Table probe units',
    'Lexer units',
    'Full units',
  ],
  ids.map((id) => {
    const a = audit[id].incremental;
    return [
      id,
      ratio(a.sameBlocks, a.equalBlocks),
      ratio(a.sameRows, a.equalRows),
      ratio(a.sameInline, a.equalInline),
      a.fullInputs,
      a.stats.fallback,
      a.stats.rebindings,
      a.stats.tables,
      a.stats.literals,
      a.stats.paragraphs,
      a.stats.plainJobs,
      a.stats.spanJobs,
      a.stats.inlineCalls,
      a.stats.inlineUnits,
      a.stats.tableUnits,
      a.lexUnits,
      audit[id].full.lexUnits,
    ];
  }),
);
lines.push(
  '## Eligible comparisons by document',
  '',
  'Include a document only if all its complete tokens and links agree with stock Marked at every update and close. Each document contributes one paired wall-time median. A win means this library took less time. The local Qwen stock and Streamdown with Marked adapters are experiments with a shared engine. The raw splitter has no token output.',
  '',
);
table(
  ['Control', 'Eligible documents', 'Wins', 'Smallest speedup', 'Largest speedup'],
  names.filter((name) => !['incremental', 'split'].includes(name)).map((name) => {
    const eligible = ids.filter((id) => [name, 'incremental'].every((arm) => {
      const row = audit[id][arm];
      return row.exact === samples[id].updates && row.finalExact;
    }));
    const speeds = eligible.map((id) => summary[id][name].pairedSpeedup);
    return [
      name,
      ratio(speeds.length, ids.length),
      ratio(speeds.filter((v) => v > 1).length, speeds.length),
      ...(speeds.length
        ? [Math.min(...speeds), Math.max(...speeds)].map((v) => v.toFixed(2) + '×')
        : ['—', '—']),
    ];
  }),
);
lines.push(
  '## Per-case results',
  '',
  'Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.',
  '',
);
for (const id of ids) {
  lines.push('### ' + id, '');
  table(
    [
      'Arm',
      'Wall ms',
      'CPU ms',
      'P95 µs',
      'Close ms',
      'Peak MiB',
      'Retained MiB',
      'Blocks',
      'Rows',
      'Full inputs',
    ],
    names.map((n) => {
      const m = summary[id][n],
        heap = memory[id][n],
        a = audit[id][n];
      return [
        n,
        m.wall.toFixed(3),
        m.cpu.toFixed(3),
        (1000 * m.p95).toFixed(2),
        m.close.toFixed(3),
        ...[heap.sampledPeak, heap.retained].map((v) => (v / 1048576).toFixed(2)),
        ratio(a.sameBlocks, a.equalBlocks),
        ratio(a.sameRows, a.equalRows),
        a.fullInputs ?? '—',
      ];
    }),
  );
}
lines.push(
  '[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)',
);
writeFileSync('results/README.md', lines.join('\n') + '\n');
writeFileSync('results/summary.json', JSON.stringify(summary, null, 2) + '\n');
