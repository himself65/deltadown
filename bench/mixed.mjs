import { fingerprint } from './fingerprint.mjs';
// Separate from bench:all. Repeat the original ten-arm rotation in fresh
// processes, then vary chunk boundaries in a warm, naturally collected run.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { marked } from 'marked';
import { arms } from './arms.mjs';
import { cases } from '../fixtures/cases.ts';

const original = cases().find((x) => x.id === 'mixed-gfm').chunks;
const source = original.join('');
const names = ['incremental', 'previous', 'vecto-main', 'vecto'];
const rounds = 20;
const processes = 6;
const sizes = [8, 16, 32, 64, 80, 128, 256];
const seed = 22547;
const info = { fingerprint, node: process.version, cpu: cpus()[0].model, rounds, processes, sizes, seed };
let sink = 0;

function median(values) {
  const sorted = values.toSorted((a, b) => a - b);
  return (sorted[Math.floor((sorted.length - 1) / 2)] + sorted[Math.floor(sorted.length / 2)]) / 2;
}

function chunksOf(size, state, text = source) {
  const chunks = [];
  for (let i = 0; i < text.length;) {
    state = (Math.imul(1664525, state) + 1013904223) >>> 0;
    const n = size / 2 + Math.floor((state / 2 ** 32) * (size + 1));
    chunks.push(text.slice(i, i + n));
    i += n;
  }
  return chunks;
}

function verify(chunks, text = source) {
  const streams = names.map((name) => arms[name]());
  let prefix = '';
  for (const chunk of chunks) {
    prefix += chunk;
    const reference = marked.lexer(prefix);
    streams.forEach((stream, i) =>
      assert.deepStrictEqual(stream.write(chunk), reference, names[i] + ' at ' + prefix.length));
  }
  assert.equal(prefix, text);
}

function warm(chunks, text = source) {
  verify(chunks, text);
  const batch = chunks.length > 100 ? 2 : 4;
  const times = Object.fromEntries(names.map((k) => [k, []]));
  // Two warm-up rotations and four timed rotations with reversed order.
  for (let i = -8; i < 16; i++) {
    const k = (i + 8) % names.length;
    const order = names.slice(k).concat(names.slice(0, k));
    if (Math.floor(i / names.length) % 2) order.reverse();
    for (const name of order) {
      const streams = Array.from({ length: batch }, () => arms[name]());
      const start = performance.now();
      for (const stream of streams)
        for (const chunk of chunks) sink += stream.write(chunk).length;
      const duration = (performance.now() - start) / batch;
      if (i >= 0) times[name].push(duration);
    }
  }
  return { writes: chunks.length, batch, times };
}

function summarize(rows) {
  return Object.fromEntries(names.slice(1).map((name) => {
    const ratios = rows.map(({ times }) =>
      times[name].map((ms, i) => ms / times.incremental[i]));
    const paired = ratios.flat();
    const perRun = ratios.map(median);
    return [name, { paired: median(paired), perRun, wins: paired.filter((x) => x > 1).length,
      pairs: paired.length, above120: paired.filter((x) => x > 1.2).length,
      runsAbove120: perRun.filter((x) => x > 1.2).length }];
  }));
}

verify(original);
const rotation = [];
for (let i = 0; i < processes; i++) {
  const times = JSON.parse(execFileSync(process.execPath,
    ['--expose-gc', 'bench/compare.mjs', '--mixed'],
    { encoding: 'utf8', env: { ...process.env, ROUNDS: String(rounds) } }));
  rotation.push({ writes: original.length, times });
}
const groups = { rotation, original: [] };
for (const n of sizes) groups[n] = [];
for (let i = 0; i < processes; i++) {
  groups.original.push(warm(original));
  for (const n of i % 2 ? sizes.toReversed() : sizes)
    groups[n].push(warm(chunksOf(n, seed + 31 * i)));
}
const summary = Object.fromEntries(Object.entries(groups).map(([k, rows]) => [k, summarize(rows)]));
mkdirSync('results', { recursive: true });
writeFileSync('results/mixed.json', JSON.stringify({ info, groups, summary, sink }, null, 2) + '\n');
for (const k of ['rotation', 'original', ...sizes]) {
  console.log(k, names.slice(1).map((n) => n + '=' + summary[k][n].paired.toFixed(3)).join(' '));
}

// Separate stress cases. Run last so these cannot warm up the original benchmark.
const text = 'reading a little further along the footpath '.repeat(96).trimEnd();
const tails = {};
for (const [label, input] of [
  ['heading', '## ' + text + ' ###'],
  ['unfinished', 'Text **' + text + '**'],
]) {
  const rows = Array.from({length: processes}, (_, i) => warm(chunksOf(32, seed + 31 * i, input), input));
  const summary = summarize(rows);
  tails[label] = { units: input.length, rows, summary };
  console.log(label, 'vs VectoJS main', summary['vecto-main'].paired.toFixed(3));
}
writeFileSync('results/tails.json', JSON.stringify({ info, tails }, null, 2) + '\n');
