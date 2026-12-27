// Holdout chosen by package metadata and file sizes before running any lexer.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { isDeepStrictEqual as same } from 'node:util';
import { marked } from 'marked';
import { createIncrementalLexer as incremental } from 'marked-incremental';
import { createIncrementalLexer as p5 } from './baselines/.p5/dist/index.js';
import { create as vecto } from './baselines/vecto-main.mjs';
import { fingerprint, scheduleHash } from './fingerprint.mjs';
import { seeds, split, targets } from './replies.mjs';

const args = process.argv.slice(2);
assert.ok(!args.length || (args.length === 1 && ['--check', '--report'].includes(args[0])));
const load = (path) => JSON.parse(readFileSync(path, 'utf8'));
const sha = (bytes) => createHash('sha256').update(bytes).digest('hex');
const lock = load('package-lock.json').packages;
const packages = [
  'estree-walker', '@types/deep-eql', '@changesets/format', 'empathic', 'yuku',
  '@jridgewell/resolve-uri', 'detect-libc', 'human-id', 'mnemonist', 'lightningcss',
  'yaml', 'shell-quote', '@vitejs/plugin-react', 'obug', 'jju',
  '@jridgewell/sourcemap-codec', 'csstype', 'cac', 'jsonc-parser',
];
const manifest = [];
const sources = packages.map((name) => {
  const dir = 'node_modules/' + name;
  const { version } = load(dir + '/package.json');
  assert.equal(version, lock[dir].version, 'Use the lockfile for ' + name);
  const file = name === 'empathic' ? 'readme.md' : 'README.md';
  const bytes = readFileSync(dir + '/' + file);
  manifest.push({ name, version, file, size: bytes.length, digest: sha(bytes) });
  return bytes.toString('utf8');
});
const schedules = targets.map((target, i) => sources.map((source) => split(source, target, seeds[i])));
const adapterFiles = ['vecto-main.mjs', 'vecto.mjs', ...['runnable.ts', 'markdown-container.ts', 'markdown-footnote.ts']
  .map((name) => '.vecto-hawk/vecto-main/' + name)];
const warmups = 6;
const rounds = 12;
const protocol = {
  library: fingerprint.library, driver: sha(readFileSync(import.meta.filename)),
  marked: load('node_modules/marked/package.json').version, markedDigest: sha(readFileSync('node_modules/marked/lib/marked.esm.js')),
  p5: '58f0f299f8e957d53a297ae57c6c82f4e2f422f2', previous: sha(readFileSync('bench/baselines/.p5/dist/index.js')),
  vectoMain: '571430dfd3ec5cad09690ad5d917dabc18251a59',
  adapter: scheduleHash(adapterFiles.map((file) => sha(readFileSync('bench/baselines/' + file)))),
  manifest, targets, seeds, scheduleHash: scheduleHash(schedules), warmups, rounds,
};
assert.equal(protocol.marked, '18.1.2');
assert.equal(protocol.markedDigest, 'e7b0919876c54c2d9ca6b927db18420a081f6fee8cf1ecfd7cb6ea97a3b55309');
assert.equal(protocol.previous, '12140f62abd24171bdc6f4af74acaf56849159682b5ed1e221fbfe2f8cbed3e0');
assert.equal(protocol.adapter, 'd879660b014707e1c3ec6d9c01ebe5f50bbcdfbd10b45f087e8e9c41de65b300');
assert.equal(scheduleHash(manifest), '4d41392973e0f1a95be3606691332ff7dafda16a92cc4c77a3202782bf57fa20');
assert.equal(protocol.scheduleHash, 'b41b8085c6a10ae4f07f52ac004998aea425e30afe917aca0bb5c0479a1045f4');

const factories = { incremental, p5, vecto };
const controls = ['p5', 'vecto'];
function audit(chunks) {
  let source = '';
  const expected = chunks.map((chunk) => {
    source += chunk;
    return marked.lexer(source);
  });
  const result = { writes: chunks.length, consumed: expected.reduce((n, list) => n + list.length, 0) };
  for (const [arm, make] of Object.entries(factories)) {
    const stream = make();
    const snapshots = [], mismatches = [], changed = [], degraded = {};
    let offset = 0;
    for (const [i, chunk] of chunks.entries()) {
      offset += chunk.length;
      const output = stream.write(chunk);
      if (same(output, expected[i])) snapshots.push([i, output]);
      else mismatches.push({ write: i + 1, offset, links: same(output.links, expected[i].links),
        payload: same(Array.from(output), Array.from(expected[i])) });
      const reason = stream.degradedReason;
      if (reason) degraded[reason] = (degraded[reason] ?? 0) + 1;
    }
    const end = same(stream.end(), expected.at(-1));
    for (const [i, output] of snapshots) if (!same(output, expected[i])) changed.push(i + 1);
    result[arm] = { mismatches, end, changed, eligible: end && !mismatches.length && !changed.length,
      ...(arm === 'vecto' ? { degraded } : { stats: stream.stats }) };
  }
  return result;
}

const cases = schedules.flatMap((group, i) => group.map((chunks, j) => {
  const auditResult = audit(chunks);
  for (const arm of Object.keys(factories)) {
    if (!auditResult[arm].eligible) console.error(packages[j], targets[i], arm, auditResult[arm]);
  }
  return { name: packages[j], target: targets[i], chunks, audit: auditResult };
}));
console.log(cases.length, 'streams,', cases.reduce((n, c) => n + c.chunks.length, 0), 'prefixes checked');
assert.ok(cases.every((c) => c.audit.incremental.eligible), 'Candidate failed parity. No timing permitted.');
if (args[0] === '--check') process.exit(0);

function time(make, chunks) {
  const stream = make();
  const writes = new Float64Array(chunks.length);
  let consumed = 0;
  const cpu = process.cpuUsage();
  const start = performance.now();
  for (let i = 0; i < chunks.length; i++) {
    const before = performance.now();
    const output = stream.write(chunks[i]);
    writes[i] = performance.now() - before;
    consumed += output.length;
  }
  const wall = performance.now() - start;
  const { user, system } = process.cpuUsage(cpu);
  return { wall, cpu: (user + system) / 1000, consumed, writeNs: Array.from(writes, (ms) => Math.round(ms * 1e6)) };
}

function order(arms, i) {
  const offset = i % arms.length;
  const rotated = arms.slice(offset).concat(arms.slice(0, offset));
  return arms.length === 3 && i % 2 ? rotated.reverse() : rotated;
}

function measure(arms, chunks, index) {
  const samples = [];
  for (let i = 0; i < rounds + warmups; i++) {
    const sample = { order: order(arms, index + i) };
    for (const arm of sample.order) sample[arm] = time(factories[arm], chunks);
    if (i >= warmups) samples.push(sample);
  }
  return samples;
}

function median(values) {
  values.sort((a, b) => a - b);
  return (values[rounds / 2 - 1] + values[rounds / 2]) / 2;
}

function summarize(samples, arms, audit, index) {
  assert.equal(samples.length, arms.length > 1 ? rounds : 0);
  const stats = {};
  if (!samples.length) return stats;
  for (const [i, sample] of samples.entries()) {
    assert.deepEqual(sample.order, order(arms, index + warmups + i));
    for (const arm of arms) {
      const { wall, cpu, consumed, writeNs } = sample[arm];
      assert.ok(Number.isFinite(wall) && wall > 0 && Number.isFinite(cpu) && cpu >= 0);
      assert.equal(consumed, audit.consumed);
      assert.equal(writeNs.length, audit.writes);
      assert.ok(writeNs.every((ns) => Number.isSafeInteger(ns) && ns >= 0));
    }
  }
  for (const arm of arms) {
    const writes = samples.flatMap((s) => s[arm].writeNs).sort((a, b) => a - b);
    stats[arm] = { wall: median(samples.map((s) => s[arm].wall)), cpu: median(samples.map((s) => s[arm].cpu)),
      p95Us: writes[Math.ceil(0.95 * writes.length) - 1] / 1000 };
    if (arm !== 'incremental') {
      const ratios = samples.map((s) => s[arm].wall / s.incremental.wall);
      stats[arm].paired = median(ratios);
      stats[arm].wins = ratios.filter((ratio) => ratio > 1).length;
    }
  }
  return stats;
}

function report(info, rows) {
  const lines = ['# Additional package READMEs', '',
    '[Method and selection](../bench/unseen.md) · [Raw data and digests](unseen.json) · [Driver](../bench/unseen.mjs)', '',
    info.node + ' · ' + info.cpu + ' · Marked ' + protocol.marked + ' · P5 ' + protocol.p5.slice(0, 7) +
    ' · VectoJS ' + protocol.vectoMain.slice(0, 7) + '. The candidate passed all ' +
    rows.reduce((n, row) => n + row.audit.writes, 0) + ' prefixes, including links, close and retained snapshots.', '',
    'Triples show **candidate / P5 / VectoJS**. Wall and CPU are median milliseconds per stream. ' +
    'Write p95 is in microseconds. Recovery counts show reference recoveries for our builds and degraded writes for VectoJS. ' +
    'Ratios are median paired control/candidate wall times. Above 1× favors the candidate. Parentheses count faster rounds out of ' +
    rounds + '. A dash means parity failed for that comparison.', ''];
  for (const [i, target] of targets.entries()) {
    const group = rows.filter((row) => row.target === target);
    lines.push('## Target ' + target + ' UTF-16 units · seed ' + seeds[i], '');
    for (const arm of controls) {
      const eligible = group.filter((row) => row.summary[arm]);
      const nonwins = (metric, list) => list.length
        ? ' The candidate tied or lost on ' + metric + ' for ' + list.map((r) => r.name).join(', ') + '.'
        : ' No ties or losses on ' + metric + '.';
      const losses = eligible.filter(({ summary: s }) => s[arm].paired <= 1);
      const tails = eligible.filter(({ summary: s }) => s[arm].p95Us <= s.incremental.p95Us);
      lines.push('- Against ' + (arm === 'p5' ? 'P5' : 'VectoJS') + ', ' + (eligible.length - losses.length) + '/' +
        eligible.length + ' faster paired wall medians.' + nonwins('wall time', losses) + nonwins('write p95', tails));
      for (const { name, audit } of group) {
        const a = audit[arm];
        if (!a.eligible) lines.push('  - Excluded ' + name + ' with ' + a.mismatches.length + '/' +
          audit.writes + ' differing writes, ' + a.changed.length + ' changed snapshots and ' +
          (a.end ? 'matching' : 'different') + ' final output.');
      }
    }
    lines.push('', '| Package | Writes | Recoveries | Wall ms | CPU ms | p95 µs | vs P5 | vs VectoJS |',
      '| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |');
    for (const { name, audit: a, summary: s } of group) {
      const values = (key) => Object.keys(factories).map((arm) => s[arm]?.[key].toFixed(3) ?? '—').join(' / ');
      const ratios = controls.map((arm) => s[arm] ? s[arm].paired.toFixed(3) + '× (' + s[arm].wins + ')' : '—');
      const degraded = Object.values(a.vecto.degraded).reduce((x, y) => x + y, 0);
      lines.push('| ' + [name + ' ' + lock['node_modules/' + name].version, a.writes,
        [a.incremental.stats.fallback, a.p5.stats.fallback, degraded].join(' / '),
        values('wall'), values('cpu'), values('p95Us'), ...ratios].join(' | ') + ' |');
    }
    lines.push('');
  }
  return lines.join('\n');
}

const path = 'results/unseen.json';
const replay = args[0] === '--report';
const saved = replay ? load(path) : null;
if (replay) {
  assert.deepEqual(saved.protocol, protocol, 'Restore the recorded driver, library, controls and schedules');
  assert.equal(saved.rows.length, cases.length);
}
const rows = cases.map(({ name, target, chunks, audit }, index) => {
  const arms = Object.keys(factories).filter((arm) => audit[arm].eligible);
  const samples = replay ? saved.rows[index].samples : arms.length > 1 ? measure(arms, chunks, index) : [];
  const row = { name, target, audit, samples, summary: summarize(samples, arms, audit, index) };
  if (replay) assert.deepEqual(row, saved.rows[index]);
  return row;
});
const info = saved?.info ?? { node: process.version, cpu: cpus()[0].model, os: process.platform, arch: process.arch };
mkdirSync('results', { recursive: true });
if (!replay) writeFileSync(path, JSON.stringify({ info, protocol, rows }) + '\n');
writeFileSync('results/unseen.md', report(info, rows));
