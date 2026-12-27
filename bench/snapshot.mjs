// Shared full-source controls use the same timers and consumption rules.
import { fingerprint } from './fingerprint.mjs';
import assert from 'node:assert/strict';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { Marked, marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

const warmups = 4;
const rounds = 12;
const version = JSON.parse(readFileSync('node_modules/marked/package.json', 'utf8')).version;
assert.equal(version, '18.1.2');

export function incrementalHtml() {
  const stream = createIncrementalLexer();
  const parser = new Marked(stream.extension);
  return { stream, update: (source) => parser.parse(source) };
}

export function auditHtml(id, inputs, controls) {
  const html = incrementalHtml();
  const entries = Object.entries(controls);
  const results = Object.fromEntries(entries.map(([key]) => [key, { html: 0, mismatches: [] }]));
  for (const [i, source] of inputs.entries()) {
    const expected = marked.parse(source);
    assert.equal(html.update(source), expected, id + ' HTML at ' + i);
    for (const [key, control] of entries) {
      if (control.update(source) === expected) results[key].html++;
      else results[key].mismatches.push(i);
    }
  }
  assert.equal(html.stream.stats.writes, inputs.length);
  return { htmlFallback: html.stream.stats.fallback, ...results };
}

function timed(make, inputs, html) {
  const stream = make();
  const writes = new Float64Array(inputs.length);
  let consumed = 0;
  const cpu = process.cpuUsage();
  const start = performance.now();
  for (let i = 0; i < inputs.length; i++) {
    const before = performance.now();
    const result = stream.update(inputs[i]);
    consumed += html ? Buffer.byteLength(result, 'utf8') : result.length;
    writes[i] = performance.now() - before;
  }
  const wall = performance.now() - start;
  const { user, system } = process.cpuUsage(cpu);
  return { wall, cpu: (user + system) / 1000, writes: Array.from(writes), consumed };
}

function median(values) {
  const sorted = values.toSorted((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return (sorted[mid] + sorted[Math.floor((sorted.length - 1) / 2)]) / 2;
}

function summary(samples) {
  const writes = samples.flatMap((s) => s.writes).sort((a, b) => a - b);
  return {
    wallMs: median(samples.map((s) => s.wall)),
    cpuMs: median(samples.map((s) => s.cpu)),
    p95Ms: writes[Math.ceil(writes.length * 0.95) - 1],
  };
}

export function pair(inputs, name, make, html, exact, candidate = html ? incrementalHtml : createIncrementalLexer) {
  const arms = { incremental: candidate, [name]: make };
  const equivalent = exact === inputs.length;
  const samples = { incremental: [], [name]: [] };
  for (let r = -warmups; r < rounds; r++) {
    const order = r % 2 ? [name, 'incremental'] : ['incremental', name];
    for (const key of order) {
      const run = timed(arms[key], inputs, html);
      if (r >= 0) samples[key].push(run);
    }
  }
  const stats = { incremental: summary(samples.incremental), [name]: summary(samples[name]) };
  if (equivalent) {
    const ratios = samples[name].map((s, i) => {
      assert.equal(s.consumed, samples.incremental[i].consumed);
      return s.wall / samples.incremental[i].wall;
    });
    stats.pairedSpeedup = median(ratios);
    stats.incrementalWins = ratios.filter((x) => x > 1).length;
  }
  return { equivalent, stats, samples };
}

export function writeResults(name, revisions, totals, output) {
  const info = { node: process.version, cpu: cpus()[0].model,
    marked: version, revisions, warmups, rounds, fingerprint };
  mkdirSync('results', { recursive: true });
  writeFileSync('results/' + name + '.json', JSON.stringify({ info, totals, output }) + '\n');
}
