// Same deltas, different outputs. Keep these diagnostics out of the parity leaderboard.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { Marked, marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { cases } from '../fixtures/cases.ts';
import { engines } from './baselines/grammars/engines.mjs';
import { fingerprint } from './fingerprint.mjs';

const mode = process.argv[2];
assert.ok([undefined, '--check', '--report'].includes(mode));
const path = 'results/grammars.json';
const load = (f) => JSON.parse(readFileSync(f, 'utf8'));
const digest = (f) => createHash('sha256').update(readFileSync(f)).digest('hex');
const protocol = {
  fingerprint, driver: digest(import.meta.filename), marked: load('node_modules/marked/package.json').version,
  engine: digest('node_modules/marked/lib/marked.esm.js'),
  adapters: digest('bench/baselines/grammars/engines.mjs'),
  lock: digest('bench/baselines/grammars/package-lock.json'),
  warmups: 6, rounds: 12,
};
assert.equal(protocol.marked, '18.1.2');
const replay = mode === '--report' ? load(path) : undefined;
if (replay) assert.deepEqual(protocol, replay.protocol);

function tokens() {
  const s = createIncrementalLexer();
  return { write: (chunk) => s.write(chunk).length, end: () => s.end().length, output: () => s.end() };
}
function html() {
  const s = createIncrementalLexer();
  const parser = new Marked(s.extension);
  let source = '', rendered = '';
  return {
    write(chunk) {
      rendered = parser.parse(source += chunk);
      return rendered.length;
    },
    end: () => rendered.length,
    output: () => rendered,
  };
}
const factories = { tokens, html, ...engines };
const arms = Object.keys(factories);
const labels = {
  tokens: 'Complete tokens', html: 'Complete HTML', incremark: 'Incremark micromark',
  incremarkDefault: 'Incremark default', streaming: 'streaming-markdown events', md4c: 'MD4C HTML',
};
assert.equal(protocol.warmups % arms.length, 0);
assert.equal(protocol.rounds % arms.length, 0);

function audit({ id, chunks }) {
  let source = '';
  const streams = Object.fromEntries(arms.map((name) => [name, factories[name]()]));
  const counts = Object.fromEntries(arms.map((name) => [name, []]));
  const md4cDifferences = [];
  const history = [];
  for (const [i, chunk] of chunks.entries()) {
    source += chunk;
    const reference = marked.lexer(source);
    const expected = marked.parse(source);
    for (const name of arms) {
      const stream = streams[name];
      const size = stream.write(chunk);
      assert.ok(Number.isSafeInteger(size) && size >= 0);
      const value = stream.output();
      if (name === 'tokens') {
        assert.deepEqual(value, reference, id);
        history.push([value, reference]);
      } else if (name === 'html') assert.equal(value, expected, id);
      else if (name === 'md4c') {
        assert.equal(size, value.length);
        if (value !== expected) md4cDifferences.push(i + 1);
      } else if (name === 'streaming') {
        assert.equal(size, value.starts + value.ends + value.texts + value.attributes);
      } else {
        assert.equal(value.type, 'root');
        assert.equal(size, value.children.length);
      }
      counts[name].push(size);
    }
  }
  for (const name of arms) counts[name].push(streams[name].end());
  assert.deepEqual(streams.tokens.output(), history.at(-1)[1]);
  for (const [value, expected] of history) assert.deepEqual(value, expected);
  return { counts, md4cDifferences, events: streams.streaming.output() };
}

function measure(name, chunks) {
  const stream = factories[name]();
  let consumed = 0;
  const durations = new Float64Array(chunks.length);
  const cpu = process.cpuUsage();
  const start = performance.now();
  for (let i = 0; i < chunks.length; i++) {
    const before = performance.now();
    consumed += stream.write(chunks[i]);
    durations[i] = performance.now() - before;
  }
  const beforeClose = performance.now();
  consumed += stream.end();
  const stop = performance.now();
  const { user, system } = process.cpuUsage(cpu);
  return {
    wall: stop - start, cpu: (user + system) / 1000, close: stop - beforeClose,
    writes: Array.from(durations, (t) => Math.round(t * 1e6)), consumed,
  };
}

function median(numbers) {
  const sorted = numbers.toSorted((a, b) => a - b);
  return (sorted[sorted.length / 2 - 1] + sorted[sorted.length / 2]) / 2;
}
function order(round) {
  const offset = round % arms.length;
  const sequence = arms.slice(offset).concat(arms.slice(0, offset));
  return Math.floor(round / arms.length) % 2 ? sequence.reverse() : sequence;
}
function sample(chunks, index) {
  const result = [];
  for (let i = 0; i < protocol.warmups + protocol.rounds; i++) {
    const round = Object.fromEntries(order(i + index * arms.length).map((arm) => [arm, measure(arm, chunks)]));
    if (i >= protocol.warmups) result.push(round);
  }
  return result;
}

const inputs = cases();
const audits = inputs.map(audit);
console.log('Audited', inputs.length, 'streams,', inputs.reduce((n, d) => n + d.chunks.length, 0), 'updates.');
if (mode === '--check') process.exit(0);
const rows = inputs.map(({ id, chunks }, index) => {
  const parity = audits[index];
  const samples = replay ? replay.rows[index].samples : sample(chunks, index);
  assert.equal(samples.length, protocol.rounds);
  for (const [i, round] of samples.entries())
    assert.deepEqual(Object.keys(round), order(i + protocol.warmups + index * arms.length));
  const summary = {};
  for (const name of arms) {
    const values = samples.map((round) => round[name]);
    const expected = parity.counts[name].reduce((a, b) => a + b);
    for (const v of values) {
      assert.equal(v.consumed, expected, id + '/' + name);
      assert.equal(v.writes.length, chunks.length);
      assert.ok(v.writes.every((ns) => Number.isSafeInteger(ns) && ns >= 0));
      assert.ok(v.wall > 0 && v.cpu >= 0 && v.close >= 0 && v.close <= v.wall);
    }
    const ns = values.flatMap((v) => v.writes).sort((a, b) => a - b);
    summary[name] = {
      wallMs: median(values.map((v) => v.wall)), cpuMs: median(values.map((v) => v.cpu)),
      closeUs: median(values.map((v) => v.close)) * 1000, p95Us: ns[Math.ceil(ns.length * 0.95) - 1] / 1000,
    };
  }
  console.log(id, ...arms.map((name) => name + '=' + summary[name].wallMs.toFixed(3)));
  return { id, updates: chunks.length, parity, samples, summary };
});
if (replay) assert.deepEqual(replay.rows, rows);
const info = replay?.info ?? { node: process.version, cpu: cpus()[0].model, platform: process.platform, arch: process.arch };
if (!replay) writeFileSync(path, JSON.stringify({ info, protocol, rows }) + '\n');
const total = rows.reduce((n, r) => n + r.updates, 0);
const different = rows.reduce((n, r) => n + r.parity.md4cDifferences.length, 0);
const report = [
  '# Streaming with different output contracts', '',
  '[Engines and configuration](../bench/baselines/grammars/README.md) · [Samples](grammars.json) · [Driver](../bench/grammars.mjs)', '',
  info.node + ' · ' + info.cpu + ' · ' + total + ' synthetic updates per pass.', '',
  'Complete tokens and complete HTML are separate runs of marked-incremental. Every update matched fresh Marked ' +
  protocol.marked + ', including links and retained token snapshots. Incremark produces an AST. ' +
  'streaming-markdown emits events consumed by counters. MD4C rebuilds HTML from the source on each update. ' +
  'It differed from Marked on ' + different + '/' + total + ' updates. Differences in grammar, output format and ' +
  'how much work is deferred until close prevent a common ranking.', '',
  'The same deltas go to each implementation. After six warmups, twelve measured rounds rotate starting order and direction. ' +
  'Timers include appending, consuming output sizes or events and finalization. They exclude stream construction, ' +
  'module and Wasm loading, validation, sanitization and the DOM. Raw samples include per-write nanoseconds. ' +
  'Stream totals and close use medians. Write p95 is the pooled nearest rank, excluding close.', '',
];
for (const [field, title] of Object.entries({
  wallMs: 'Wall time per stream (ms)', cpuMs: 'Process CPU per stream (ms)',
  p95Us: 'Write p95 (µs)', closeUs: 'Close (µs)',
})) {
  report.push('## ' + title, '', '| Input | Updates | ' + arms.map((a) => labels[a]).join(' | ') + ' |',
    '| --- | ---: |' + ' ---: |'.repeat(arms.length));
  for (const r of rows)
    report.push('| ' + [r.id, r.updates, ...arms.map((a) => r.summary[a][field].toFixed(3))].join(' | ') + ' |');
  report.push('');
}
writeFileSync('results/grammars.md', report.join('\n'));
