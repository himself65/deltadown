import { fingerprint } from './fingerprint.mjs';
// Measure the optional Marked hook, where the input is a complete prefix
// and the result is a full HTML string. No splitter adapters or DOM.
import assert from 'node:assert/strict';
import { performance } from 'node:perf_hooks';
import { writeFileSync, mkdirSync } from 'node:fs';
import { Marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { createIncrementalLexer as previous } from './baselines/.prior/dist/index.js';
import { cases } from '../fixtures/cases.ts';

const rounds = Number(process.env.ROUNDS ?? 12);
if (!(Number.isInteger(rounds) && rounds > 0)) throw new Error('Bad round count');
const arms = { stock: () => null, previous, incremental: createIncrementalLexer };
const names = Object.keys(arms);
const output = {};
function make(name) {
  const stream = arms[name]();
  return { stream, parser: stream ? new Marked(stream.extension) : new Marked() };
}
function timed(name, inputs) {
  const { stream, parser } = make(name);
  const writes = new Float64Array(inputs.length);
  let bytes = 0;
  const cpu = process.cpuUsage();
  const t = performance.now();
  for (let i = 0; i < inputs.length; i++) {
    const start = performance.now();
    bytes += Buffer.byteLength(parser.parse(inputs[i]), 'utf8');
    writes[i] = performance.now() - start;
  }
  const wall = performance.now() - t;
  const { user, system } = process.cpuUsage(cpu);
  if (stream) assert.equal(stream.stats.writes, inputs.length);
  return { wall, cpu: (user + system) / 1000, writes: Array.from(writes), bytes };
}
for (const { id, chunks } of cases()) {
  let text = '';
  const inputs = chunks.map((c) => (text += c));
  const ref = new Marked();
  const html = inputs.map((s) => ref.parse(s));
  const expected = html.reduce((a, s) => a + Buffer.byteLength(s, 'utf8'), 0);
  const group = Object.fromEntries(names.map((n) => [n, []]));
  for (const name of names) {
    const { parser } = make(name);
    for (let i = 0; i < inputs.length; i++)
      assert.equal(parser.parse(inputs[i]), html[i], name + ' ' + id + ' ' + i);
  }
  const order = [];
  for (let n = -3; n < rounds; n++) {
    const at = (n + names.length) % names.length;
    const rotation = names.slice(at).concat(names.slice(0, at));
    if (Math.floor(n / names.length) % 2) rotation.reverse();
    if (n >= 0) order.push(rotation);
    for (const name of rotation) {
      const sample = timed(name, inputs);
      assert.equal(sample.bytes, expected);
      if (n >= 0) group[name].push(sample);
    }
  }
  output[id] = { updates: inputs.length, order, group };
  console.log(id, 'verified', inputs.length, 'HTML prefixes', expected, 'cumulative bytes');
}
mkdirSync('results', { recursive: true });
writeFileSync('results/html.json', JSON.stringify({ rounds, output, fingerprint }) + '\n');
