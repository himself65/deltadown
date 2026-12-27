import { fingerprint } from './fingerprint.mjs';
import { performance } from 'node:perf_hooks';
import { mkdirSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { arms } from './arms.mjs';
import { cases } from '../fixtures/cases.ts';

if (!global.gc) throw new Error('Run node --expose-gc bench/compare.mjs');
const mixedOnly = process.argv.includes('--mixed');
const rounds = Number(process.env.ROUNDS ?? 20);
if (!(Number.isInteger(rounds) && rounds > 0)) throw new Error('Bad round count');
const info = {
  fingerprint,
  version: process.version,
  cpu: cpus()[0].model,
  os: process.platform,
  arch: process.arch,
  rounds,
};
const names = Object.keys(arms);
const samples = {};
let sink = 0;
function median(a) {
  const sorted = a.toSorted((x, y) => x - y);
  return (sorted[Math.floor((a.length - 1) / 2)] + sorted[Math.floor(a.length / 2)]) / 2;
}
function timed(stream, chunks) {
  const elapsed = new Float64Array(chunks.length);
  let output;
  const cpu = process.cpuUsage();
  const start = performance.now();
  for (let i = 0; i < chunks.length; i++) {
    const t = performance.now();
    output = stream.write(chunks[i]);
    elapsed[i] = performance.now() - t;
    sink += output.length;
  }
  const duration = performance.now() - start;
  const { user, system } = process.cpuUsage(cpu);
  const beforeEnd = performance.now();
  if (stream.end) output = stream.end();
  const end = performance.now() - beforeEnd;
  sink += output.length;
  return { wall: duration, cpu: (user + system) / 1000, end, writes: Array.from(elapsed) };
}

for (const { id, chunks } of cases()) {
  if (mixedOnly && id !== 'mixed-gfm') continue;
  const runs = Object.fromEntries(names.map((name) => [name, []]));
  const order = [];
  samples[id] = { bytes: Buffer.byteLength(chunks.join('')), updates: chunks.length, runs, order };
  for (let n = -2; n < rounds; n++) {
    // Rotate through every position. Reverse the second cycle.
    const rotation = (n + names.length) % names.length;
    const ids = names.slice(rotation).concat(names.slice(0, rotation));
    if (Math.floor(n / names.length) % 2) ids.reverse();
    if (n >= 0) order.push(ids);
    for (const name of ids) {
      const stream = await arms[name]();
      global.gc();
      const sample = timed(stream, chunks);
      if (n >= 0) runs[name].push(sample);
    }
  }
  if (mixedOnly) {
    // The parent collects fresh processes without overwriting the full suite.
    console.log(JSON.stringify(Object.fromEntries(names.map((name) => [
      name, runs[name].map((sample) => sample.wall),
    ]))));
    continue;
  }
  console.log(id, ...names.map((n) => n + '=' + median(runs[n].map((x) => x.wall)).toFixed(3)));
}
if (!mixedOnly) {
  mkdirSync('results', { recursive: true });
  writeFileSync('results/timing.json', JSON.stringify({ info, samples, sink }) + '\n');
}
