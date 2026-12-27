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

// Mixed replies and the phase suite compare against P6. The local and
// fence tracks keep P2, with P1 as the third engine on the local track.
const flags = process.argv.slice(2).filter((arg) => arg.startsWith('--'));
const local = flags.includes('--local');
const fences = flags.includes('--fences');
const phase = flags.includes('--phase');
const prior = local || fences ? 'p2' : 'p6';
function codeSamples(seed = 1978823) {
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
    [name, [split(src, 48, seed)]]));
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
function suite() {
  return Object.fromEntries(cases().map(({ id, chunks }) => [id, [chunks]]));
}
function taskSamples() {
  const tasks = Array.from({ length: 80 }, (_, i) =>
    '- [' + (i % 3 ? 'x' : ' ') + '] Inspect section ' + i);
  const checklist = tasks.join('\n') + '\n\nEnd.';
  const loose = tasks.join('\n\n') + '\n\nEnd.';
  const nested = tasks.map((item) => item + '\n  - Read **notes**.').join('\n');
  return Object.fromEntries(Object.entries({ checklist, loose, nested }).map(([name, src]) =>
    [name, [split(src, 48, 1978823)]]));
}
function phaseSamples() {
  const alternate = codeSamples(1978824);
  return { ...suite(), ...codeSamples(), 'js-alt': alternate.js, 'docs-alt': alternate.docs, ...taskSamples() };
}
const inputs = phase ? phaseSamples()
  : local ? suite() : fences ? codeSamples() : replies();
const engines = {
  current: async () => (await import('marked-incremental')).createIncrementalLexer,
  [prior]: async () => (await import('./baselines/.' + prior + '/dist/index.js')).createIncrementalLexer,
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

// Count identities against consecutive full snapshots, outside timing.
// The dedicated task inputs each have one top-level list at index zero.
function taskIdentity(row, before, after, expected, actual) {
  if (!before) return;
  for (let i = 0; i < Math.min(before.length, after.length); i++) {
    if (!same(before[i], after[i])) continue;
    row.equal++;
    for (const name of Object.keys(actual)) {
      const item = actual[name][0]?.items?.[i];
      if (item && item === expected[name][0]?.items?.[i]) row[name]++;
    }
  }
}

async function check() {
  const factories = await Promise.all(Object.values(engines).map((load) => load()));
  let prefixes = 0;
  const counters = [];
  const mismatches = {};
  for (const [id, schedules] of Object.entries(inputs)) {
    const failures = mismatches[id] = [];
    for (const [schedule, chunks] of schedules.entries()) {
      const tasks = phase && ['checklist', 'loose', 'nested'].includes(id);
      const identity = tasks ? { equal: 0, current: 0, [prior]: 0, [control]: 0 } : undefined;
      let prefix = '';
      let before;
      let previousOutput;
      const [current, previous, baseline] = factories.map((make) => make());
      for (const [i, chunk] of chunks.entries()) {
        prefix += chunk;
        const ref = marked.lexer(prefix);
        const output = { current: current.write(chunk), [prior]: previous.write(chunk), [control]: baseline.write(chunk) };
        assert.deepStrictEqual(output.current, ref, id + ' current at ' + i);
        assert.deepStrictEqual(output[prior], ref, id + ' ' + prior + ' at ' + i);
        if (!same(output[control], ref)) failures.push({ schedule, index: i });
        if (identity) {
          assert.equal(ref[0].type, 'list');
          taskIdentity(identity, before, ref[0].items, previousOutput, output);
          before = ref[0].items;
          previousOutput = output;
        }
        prefixes++;
      }
      counters.push({ id, schedule, identity, writes: chunks.length, current: current.stats, [prior]: previous.stats });
    }
    if (!fences && !phase) assert.equal(failures.length, 0, id + ' control mismatch');
  }
  return { prefixes, counters, mismatches };
}

if (process.argv[2] && !process.argv[2].startsWith('--')) {
  const data = await sample(process.argv[2], process.argv[3] === 'reverse');
  console.log(JSON.stringify(data));
} else {
  // Only the parent needs the bundle and actual per-track schedule hashes.
  const { fingerprint, scheduleHash } = await import('./fingerprint.mjs');
  const { prefixes, counters, mismatches } = await check();
  if (phase && flags.includes('--report')) {
    const { phaseReport } = await import('./phase-report.mjs');
    phaseReport({ counters, scheduleHash: scheduleHash(inputs), mismatches, median, prefixes });
    process.exit(0);
  }
  if (flags.includes('--check')) {
    if (phase) for (const c of counters) {
      if (c.identity || c.id === 'js' || c.id === 'docs' || c.id === 'types')
        console.log(c.id, c.current.full, c.current.lexCalls, c.current.lexUnits, c.identity ?? '');
    }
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
      assert.equal(samples.current.consumed[key], samples[prior].consumed[key]);
      if (!mismatches[key].length)
        assert.equal(samples.current.consumed[key], samples[control].consumed[key]);
    }
    runs.push({ order, direction, samples });
  }
  const summary = {};
  for (const key of Object.keys(inputs)) {
    const result = summary[key] = {};
    for (const arm of [prior, control]) {
      if (arm === control && mismatches[key].length) continue;
      const ratios = runs.map(({ samples }) =>
        median(samples[arm].times[key]) / median(samples.current.times[key]));
      result[arm] = { median: median(ratios), ratios };
    }
    console.log(key, result[prior].median.toFixed(3), result[control]?.median.toFixed(3) ?? 'different output');
  }
  const info = { fingerprint, scheduleHash: scheduleHash(inputs),
    node: process.version, cpu: cpus()[0].model, warmups, rounds, prefixes };
  const output = phase ? 'results/isolated-phase.json' : local ? 'results/isolated-local.json' : fences ? 'results/isolated-fences.json' : 'results/isolated.json';
  writeFileSync(output, JSON.stringify({ info, summary, runs, counters, mismatches }) + '\n');
}
