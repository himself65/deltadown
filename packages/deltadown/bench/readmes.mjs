// Complete TokensList outputs from two append APIs. Run from the package root.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { isDeepStrictEqual as same } from 'node:util';
import { marked } from 'marked';
import { createIncrementalLexer } from 'deltadown';
import { createIncrementalLexer as p6 } from './baselines/.p6/dist/index.js';
import { create as vecto } from './baselines/vecto-main.mjs';
import { fingerprint, scheduleHash } from './fingerprint.mjs';
import { split } from './replies.mjs';

const args = process.argv.slice(2);
assert.ok(!args.length || (args.length === 1 && ['--check', '--report'].includes(args[0])));
const replay = args[0] === '--report';
const path = 'results/readmes.json';
const packages = ['marked', 'react', 'react-dom', 'typescript', 'vite', 'vitest', 'tsdown', 'playwright', 'postcss', 'picomatch'];
const locales = ['en', 'es', 'fr', 'hi', 'ja', 'kr', 'pl', 'pt-BR', 'ru', 'uk', 'zh-CN', 'zh-TW'];
const target = 80;
const seed = 958134;
const rounds = 16;
const warmups = 4;
const sha256 = (bytes) => createHash('sha256').update(bytes).digest('hex');
const load = (file) => JSON.parse(readFileSync(file, 'utf8'));
const lock = load('../../package-lock.json').packages;
const inputs = [
  ...packages.map((name) => [name, 'README.md']),
  ...locales.map((lang) => ['@biomejs/biome', lang === 'en' ? 'README.md' : 'README.' + lang + '.md']),
].map(([name, file]) => {
  const dir = 'node_modules/' + name;
  const { version } = load('../../' + dir + '/package.json');
  assert.equal(version, lock[dir].version, 'Use the lockfile for ' + name);
  const bytes = readFileSync('../../' + dir + '/' + file);
  const chunks = split(bytes.toString('utf8'), target, seed);
  return { name, version, file, digest: sha256(bytes), size: bytes.length, chunks };
});
const manifest = inputs.map(({ chunks, ...doc }) => doc);
const adapterFiles = ['vecto-main.mjs', 'vecto.mjs', ...['runnable.ts', 'markdown-container.ts', 'markdown-footnote.ts']
  .map((name) => '.vecto-hawk/vecto-main/' + name)];
const protocol = {
  library: fingerprint.library, previous: sha256(readFileSync('bench/baselines/.p6/dist/index.js')), manifest, scheduleHash: scheduleHash(inputs.map((d) => d.chunks)),
  vectoMain: '571430dfd3ec5cad09690ad5d917dabc18251a59',
  adapter: scheduleHash(adapterFiles.map((file) => sha256(readFileSync('bench/baselines/' + file)))),
  marked: manifest[0].version, target, seed, warmups, rounds,
};
assert.equal(protocol.marked, '18.1.2');
assert.equal(protocol.adapter, 'd879660b014707e1c3ec6d9c01ebe5f50bbcdfbd10b45f087e8e9c41de65b300',
  'Restore the pinned VectoJS adapter and run node bench/baselines/fetch-vecto-hawk.mjs');
assert.equal(scheduleHash(manifest), 'a81ba4a261a6106a5c146816b61fe80a46c407bf19da66c36b5a73d443aa9f37',
  'README corpus changed. Check package versions and file digests before updating the corpus.');
assert.equal(protocol.scheduleHash, '46a39c833fa77640849d16a5d5953e75a4cff61233f0846240aa947f85bbbb7f');

function audit({ name, file, chunks }) {
  let source = '';
  const ours = createIncrementalLexer();
  const control = vecto();
  const previous = p6();
  const mismatches = [];
  const degraded = {};
  const snapshots = [];
  let consumed = 0;
  let expected;
  for (const [i, chunk] of chunks.entries()) {
    source += chunk;
    expected = marked.lexer(source);
    const prior = previous.write(chunk);
    assert.ok(same(prior, expected), name + '/' + file + ' P6 mismatch at write ' + (i + 1));
    const actual = ours.write(chunk);
    assert.ok(same(actual, expected), name + '/' + file + ' candidate mismatch at write ' + (i + 1));
    consumed += expected.length;
    const other = control.write(chunk);
    if (!same(other, expected)) {
      mismatches.push({ write: i + 1, offset: source.length,
        payload: same(Array.from(other), Array.from(expected)), links: same(other.links, expected.links) });
    }
    snapshots.push({ expected, actual, other, prior });
    const reason = control.degradedReason;
    if (reason) degraded[reason] = (degraded[reason] ?? 0) + 1;
  }
  assert.ok(same(ours.end(), expected), name + '/' + file + ' candidate end mismatch');
  assert.ok(same(previous.end(), expected), name + '/' + file + ' P6 end mismatch');
  const end = same(control.end(), expected);
  // Compare old values with independent references again after the stream closes.
  const changed = [];
  for (const [i, frame] of snapshots.entries()) {
    assert.ok(same(frame.actual, frame.expected), name + '/' + file + ' mutated snapshot ' + (i + 1));
    assert.ok(same(frame.prior, frame.expected), name + '/' + file + ' mutated P6 snapshot ' + (i + 1));
    if (!same(frame.other, frame.expected) && !mismatches.some((m) => m.write === i + 1)) changed.push(i + 1);
  }
  return { writes: chunks.length, consumed, stats: ours.stats, p6: previous.stats, degraded, mismatches, end, changed,
    eligible: !mismatches.length && end && !changed.length };
}

function time(create, chunks) {
  const stream = create();
  const writes = new Float64Array(chunks.length);
  let consumed = 0;
  const cpu = process.cpuUsage();
  const start = performance.now();
  for (let i = 0; i < chunks.length; i++) {
    const t = performance.now();
    const tokens = stream.write(chunks[i]);
    writes[i] = performance.now() - t;
    consumed += tokens.length;
  }
  const wall = performance.now() - start;
  const { user, system } = process.cpuUsage(cpu);
  return { wall, cpu: (user + system) / 1000, writes: Array.from(writes), consumed };
}

const engines = { incremental: createIncrementalLexer, vecto };
function measure(chunks, index) {
  const samples = [];
  for (let r = -warmups; r < rounds; r++) {
    const order = (r + index) % 2 ? ['vecto', 'incremental'] : ['incremental', 'vecto'];
    const sample = { first: order[0] };
    for (const arm of order) sample[arm] = time(engines[arm], chunks);
    if (r >= 0) samples.push(sample);
  }
  return samples;
}

function median(values) {
  assert.equal(values.length, rounds);
  const sorted = values.toSorted((a, b) => a - b);
  return (sorted[rounds / 2 - 1] + sorted[rounds / 2]) / 2;
}

function summary(samples, check, index) {
  assert.equal(samples.length, rounds);
  const result = {};
  for (const arm of Object.keys(engines)) {
    const values = samples.map((pair, r) => {
      assert.equal(pair.first, (r + index) % 2 ? 'vecto' : 'incremental');
      const value = pair[arm];
      assert.ok(value.wall > 0 && Number.isFinite(value.wall) && Number.isFinite(value.cpu) && value.cpu >= 0);
      assert.equal(value.writes.length, check.writes);
      assert.ok(value.writes.every((ms) => Number.isFinite(ms) && ms >= 0));
      assert.equal(value.consumed, check.consumed);
      return value;
    });
    const writes = values.flatMap((v) => v.writes).sort((a, b) => a - b);
    result[arm] = { wall: median(values.map((v) => v.wall)), cpu: median(values.map((v) => v.cpu)),
      p95: writes[Math.ceil(writes.length * 0.95) - 1] };
  }
  const ratios = samples.map((s) => s.vecto.wall / s.incremental.wall);
  return { ...result, paired: median(ratios), wins: ratios.filter((r) => r > 1).length };
}

function report(info, rows) {
  const lines = ['# Unmodified package READMEs', '',
    '[Protocol](../bench/readmes.md) · [Raw pairs, mismatches and digests](readmes.json) · [Driver](../bench/readmes.mjs)', '',
    info.node + ' · ' + info.cpu + ' · Marked ' + protocol.marked + ' · VectoJS ' + protocol.vectoMain.slice(0, 7) + '. ' +
    rows.reduce((sum, row) => sum + row.audit.writes, 0) + ' prefixes. Every candidate output, including links and past snapshots, matched stock Marked.', '',
    'Wall and CPU are median milliseconds per stream. Write p95 is in microseconds. Each pair of numbers lists this library first and VectoJS second. Speedup is the median of ' +
    rounds + ' paired VectoJS times divided by ours. Values below 1× favor VectoJS. Only documents passing every parity check enter timing.', ''];
  for (const [label, subset] of [
    ['Package READMEs', rows.slice(0, packages.length)],
    ['Biome language variants of one README', rows.slice(packages.length)],
  ]) {
    const eligible = subset.filter((r) => r.summary);
    lines.push('## ' + label, '', eligible.filter((r) => r.summary.paired > 1).length +
      ' faster document medians out of ' + eligible.length + ' eligible. ' + (subset.length - eligible.length) + ' excluded.', '',
      '| Document | Exact writes by VectoJS | Recoveries / degraded writes | Wall ms | CPU ms | p95 µs | Speedup | Pairs won |',
      '| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |');
    for (const { index, audit: a, summary: s } of subset) {
      const d = manifest[index];
      const doc = d.name === '@biomejs/biome' ? d.file : d.name + ' ' + d.version;
      const pair = (key, factor = 1) => s
        ? [s.incremental, s.vecto].map((arm) => (arm[key] * factor).toFixed(3)).join(' / ') : '—';
      lines.push('| ' + [doc, (a.writes - a.mismatches.length) + '/' + a.writes,
        a.stats.fallback + ' / ' + Object.values(a.degraded).reduce((x, y) => x + y, 0),
        pair('wall'), pair('cpu'), pair('p95', 1000), s ? s.paired.toFixed(3) + '×' : '—',
        s ? s.wins + '/' + rounds : '—'].join(' | ') + ' |');
    }
    lines.push('');
  }
  lines.push('## Work sent to the block lexer', '',
    'P6 at `33aed7c` is a diagnostic control in the untimed audit. Both revisions matched all the reference prefixes. UTF-16 units count the total input to block calls, including repeated text. Local scans, inline calls, allocating arrays and rendering are outside these counters.', '',
    '| Input | P6 units | P7 units | P6 calls | P7 calls |',
    '| --- | ---: | ---: | ---: | ---: |');
  for (const { index, audit: a } of rows) {
    const d = manifest[index];
    const label = d.name === '@biomejs/biome' ? d.file : d.name;
    lines.push('| ' + [label, a.p6.lexUnits, a.stats.lexUnits, a.p6.lexCalls, a.stats.lexCalls].join(' | ') + ' |');
  }
  lines.push('', 'Translations share a template. They are reported separately from the ten package documents. The two recovery counters have different meanings. See the protocol for coverage and exclusions.', '');
  return lines.join('\n');
}

const audits = inputs.map((doc) => {
  const result = audit(doc);
  console.log(doc.name, doc.file, 'VectoJS', result.writes - result.mismatches.length, '/', result.writes, 'eligible', result.eligible);
  return result;
});
if (args[0] === '--check') process.exit(0);

const saved = replay ? load(path) : null;
if (replay) {
  assert.deepEqual(saved.protocol, protocol, 'Rebuild the recorded bundle and restore matching inputs');
  assert.equal(saved.rows.length, inputs.length);
}
const rows = inputs.map(({ chunks }, index) => {
  const audit = audits[index];
  const row = saved?.rows[index];
  if (replay) {
    assert.equal(row.index, index);
    assert.deepEqual(row.audit, audit);
  }
  const samples = replay ? row.samples : audit.eligible ? measure(chunks, index) : [];
  if (!audit.eligible) assert.equal(samples.length, 0);
  const stats = audit.eligible ? summary(samples, audit, index) : null;
  if (replay) assert.deepEqual(row.summary, stats);
  return { index, audit, samples, summary: stats };
});
const info = saved?.info ?? { node: process.version, cpu: cpus()[0].model, os: process.platform, arch: process.arch };
mkdirSync('results', { recursive: true });
if (!replay) writeFileSync(path, JSON.stringify({ info, protocol, rows }) + '\n');
writeFileSync('results/readmes.md', report(info, rows));
