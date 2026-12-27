// Each sample runs a single implementation in a fresh process. Stock Marked
// and the controls cannot train the candidate's JIT feedback, or vice versa.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { marked } from 'marked';
import { cases } from '../fixtures/cases.ts';
import { docs, targets, seeds, split } from './replies.mjs';

// The local track compares the same versions on all 15 suite inputs
// with P1 as the third engine. The default track covers mixed replies.
const local = process.argv.includes('--local');
function replies() {
  const mixed = cases().find((x) => x.id === 'mixed-gfm').chunks;
  const inputs = { 'mixed-gfm': [mixed] };
  for (const [name, blocks] of Object.entries(docs)) {
    for (const size of targets) {
      inputs[name + '-' + size] = seeds.map((s) => split(blocks.join('\n\n'), size, s));
    }
  }
  return inputs;
}
const inputs = local
  ? Object.fromEntries(cases().map(({ id, chunks }) => [id, [chunks]]))
  : replies();
const engines = {
  current: async () => (await import('marked-incremental')).createIncrementalLexer,
  beforeQueue: async () => (await import('./baselines/.before-queue/dist/index.js')).createIncrementalLexer,
};
if (local) engines.p1 = async () => (await import('./baselines/.prior/dist/index.js')).createIncrementalLexer;
else engines.vecto = async () => (await import('./baselines/vecto-main.mjs')).create;
const control = local ? 'p1' : 'vecto';
const warmups = 16, rounds = 24;
function median(xs) {
  const a = xs.toSorted((x, y) => x - y);
  return (a[a.length / 2 - 1] + a[a.length / 2]) / 2;
}

async function sample(engine, reverse) {
  const make = await engines[engine]();
  const cases = Object.entries(inputs);
  const times = {};
  let sink = 0;
  for (const [name, schedules] of reverse ? cases.reverse() : cases) {
    const ms = times[name] = [];
    for (let r = -warmups; r < rounds; r++) {
      const streams = schedules.map(() => make());
      const start = performance.now();
      for (let i = 0; i < schedules.length; i++) {
        for (const chunk of schedules[i]) sink += streams[i].write(chunk).length;
      }
      const elapsed = performance.now() - start;
      if (r >= 0) ms.push(elapsed / streams.length);
    }
  }
  return { times, sink };
}

async function check() {
  const factories = await Promise.all(Object.values(engines).map((load) => load()));
  let prefixes = 0;
  for (const chunks of Object.values(inputs).flat()) {
    let prefix = '';
    const streams = factories.map((make) => make());
    for (const chunk of chunks) {
      prefix += chunk;
      const ref = marked.lexer(prefix);
      for (const stream of streams) assert.deepStrictEqual(stream.write(chunk), ref);
      prefixes++;
    }
  }
  return prefixes;
}

if (process.argv[2] && process.argv[2] !== '--local') {
  const data = await sample(process.argv[2], process.argv[3] === 'reverse');
  console.log(JSON.stringify(data));
} else {
  const prefixes = await check();
  const names = Object.keys(engines);
  const runs = [];
  for (let n = 0; n < 6; n++) {
    const order = names.slice(n % 3).concat(names.slice(0, n % 3));
    if (n % 2) order.reverse();
    const direction = n % 2 ? 'reverse' : 'forward';
    const samples = {};
    for (const arm of order) {
      samples[arm] = JSON.parse(execFileSync(process.execPath,
        [import.meta.filename, arm, direction, ...(local ? ['--local'] : [])], { encoding: 'utf8' }));
    }
    assert.equal(new Set(order.map((k) => samples[k].sink)).size, 1);
    runs.push({ order, direction, samples });
  }
  const summary = {};
  for (const key of Object.keys(inputs)) {
    const result = summary[key] = {};
    for (const arm of ['beforeQueue', control]) {
      const ratios = runs.map(({ samples }) =>
        median(samples[arm].times[key]) / median(samples.current.times[key]));
      result[arm] = { median: median(ratios), ratios };
    }
    console.log(key, result.beforeQueue.median.toFixed(3), result[control].median.toFixed(3));
  }
  const info = { node: process.version, cpu: cpus()[0].model, warmups, rounds, prefixes };
  const output = local ? 'results/isolated-local.json' : 'results/isolated.json';
  writeFileSync(output, JSON.stringify({ info, summary, runs }) + '\n');
}
