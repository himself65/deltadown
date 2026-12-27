// Each sample runs a single implementation in a fresh process. Stock Marked
// and the controls cannot train the candidate's JIT feedback, or vice versa.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { isDeepStrictEqual as same } from 'node:util';
import { marked } from 'marked';
import { cases } from '../fixtures/cases.ts';
import { docs, targets, seeds, split } from './replies.mjs';

// The local track compares the same versions on all 15 suite inputs
// with P1 as the third engine. The default track covers mixed replies.
const flags = process.argv.slice(2).filter((arg) => arg.startsWith('--'));
const local = flags.includes('--local');
const fences = flags.includes('--fences');
function codeSamples() {
  const js = '```js\n' + Array.from({ length: 144 }, (_, i) =>
    'const label' + i + ' = `row ${index} of ${count}`;\n').join('') + '```\n\nDone.';
  const types = 'See [record format](/types).\r\n\r\n```ts\n' + Array.from({ length: 144 }, (_, i) =>
    'type Row' + i + ' = { [key: string]: number };\n').join('') + '```\n\nComplete.';
  const docs = '````markdown\n' + 'Use `print` here.\n\n```py\nprint("hello")\n```\n\n'.repeat(120)
    + '````\n\nNext.';
  // A genuine reference can cross the opening line. This case must
  // continue to exercise the global recovery path, even inside code.
  const refs = '[crossing\n\n~~~\n' + 'value\n'.repeat(400) + ']: /page\n\n[crossing]';
  return Object.fromEntries(Object.entries({ js, docs, types, refs }).map(([name, src]) =>
    [name, [split(src, 48, 1978823)]]));
}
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
  : fences ? codeSamples() : replies();
const engines = {
  current: async () => (await import('marked-incremental')).createIncrementalLexer,
  p2: async () => (await import('./baselines/.p2/dist/index.js')).createIncrementalLexer,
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
  const consumed = {};
  for (const [name, schedules] of reverse ? cases.reverse() : cases) {
    let sink = 0;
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
    consumed[name] = sink;
  }
  return { times, consumed };
}

async function check() {
  const factories = await Promise.all(Object.values(engines).map((load) => load()));
  let prefixes = 0;
  const counters = [];
  const mismatches = {};
  for (const [id, schedules] of Object.entries(inputs)) {
    const failures = mismatches[id] = [];
    for (const [schedule, chunks] of schedules.entries()) {
      let prefix = '';
      const [current, p2, baseline] = factories.map((make) => make());
      for (const [i, chunk] of chunks.entries()) {
        prefix += chunk;
        const ref = marked.lexer(prefix);
        assert.deepStrictEqual(current.write(chunk), ref, id + ' current at ' + i);
        assert.deepStrictEqual(p2.write(chunk), ref, id + ' P2 at ' + i);
        if (!same(baseline.write(chunk), ref)) failures.push({ schedule, index: i });
        prefixes++;
      }
      counters.push({ id, schedule, writes: chunks.length, current: current.stats, p2: p2.stats });
    }
    if (!fences) assert.equal(failures.length, 0, id + ' control mismatch');
  }
  return { prefixes, counters, mismatches };
}

if (process.argv[2] && !process.argv[2].startsWith('--')) {
  const data = await sample(process.argv[2], process.argv[3] === 'reverse');
  console.log(JSON.stringify(data));
} else {
  const { prefixes, counters, mismatches } = await check();
  if (process.argv.includes('--check')) {
    console.log(prefixes, 'prefixes checked, control differences', mismatches);
    process.exit(0);
  }
  const names = Object.keys(engines);
  const runs = [];
  for (let n = 0; n < 6; n++) {
    const order = names.slice(n % 3).concat(names.slice(0, n % 3));
    if (n % 2) order.reverse();
    const direction = n % 2 ? 'reverse' : 'forward';
    const samples = {};
    for (const arm of order) {
      samples[arm] = JSON.parse(execFileSync(process.execPath,
        [import.meta.filename, arm, direction, ...flags], { encoding: 'utf8' }));
    }
    for (const key of Object.keys(inputs)) {
      assert.equal(samples.current.consumed[key], samples.p2.consumed[key]);
      if (!mismatches[key].length)
        assert.equal(samples.current.consumed[key], samples[control].consumed[key]);
    }
    runs.push({ order, direction, samples });
  }
  const summary = {};
  for (const key of Object.keys(inputs)) {
    const result = summary[key] = {};
    for (const arm of ['p2', control]) {
      if (arm === control && mismatches[key].length) continue;
      const ratios = runs.map(({ samples }) =>
        median(samples[arm].times[key]) / median(samples.current.times[key]));
      result[arm] = { median: median(ratios), ratios };
    }
    console.log(key, result.p2.median.toFixed(3), result[control]?.median.toFixed(3) ?? 'different output');
  }
  const info = { node: process.version, cpu: cpus()[0].model, warmups, rounds, prefixes };
  const output = local ? 'results/isolated-local.json' : fences ? 'results/isolated-fences.json' : 'results/isolated.json';
  writeFileSync(output, JSON.stringify({ info, summary, runs, counters, mismatches }) + '\n');
}
