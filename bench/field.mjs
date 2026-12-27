// Additional snapshot controls. Keep the original append benchmark's arm order unchanged.
import assert from 'node:assert/strict';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { isDeepStrictEqual as same } from 'node:util';
import { Marked, marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { cases } from '../fixtures/cases.ts';
import { loviaHtml, openTuiTokens, revisions, svelteTokens } from './baselines/field.mjs';

const checkOnly = process.argv.includes('--check');
const warmups = 4;
const rounds = 12;

function incrementalHtml() {
  const stream = createIncrementalLexer();
  const parser = new Marked(stream.extension);
  return { stream, update: (source) => parser.parse(source) };
}

function svelteHtml() {
  const stream = svelteTokens();
  return { update: (source) => marked.parser(stream.update(source)) };
}

function audit(id, inputs) {
  const stream = createIncrementalLexer();
  const html = incrementalHtml();
  const tui = openTuiTokens();
  const window = svelteTokens();
  const svelte = { exact: 0, payload: 0, links: 0, html: 0, tailWindows: 0 };
  const lovia = loviaHtml();
  const opentui = { exact: 0, payload: 0, links: 0, stableLinks: 0, html: 0 };
  let loviaExact = 0;
  for (const [i, source] of inputs.entries()) {
    const ref = marked.lexer(source);
    const expected = marked.parse(source);
    assert.deepStrictEqual(stream.update(source), ref, id + ' tokens at ' + i);
    assert.equal(html.update(source), expected, id + ' HTML at ' + i);
    const raw = tui.update(source);
    if (same(raw, ref)) opentui.exact++;
    if (same(Array.from(raw), Array.from(ref))) opentui.payload++;
    if (same(raw.links, ref.links)) opentui.links++;
    // Separate diagnostic only. Never attach this partial dictionary to the returned tokens.
    if (same(Object.assign(Object.create(null), tui.stableLinks), ref.links)) opentui.stableLinks++;
    if (marked.parser(raw) === expected) opentui.html++;
    const tokens = window.update(source);
    if (same(tokens, ref)) svelte.exact++;
    if (same(Array.from(tokens), Array.from(ref))) svelte.payload++;
    if (same(tokens.links, ref.links)) svelte.links++;
    if (window.usedTailWindow) svelte.tailWindows++;
    if (marked.parser(tokens) === expected) svelte.html++;
    if (lovia.update(source) === expected) loviaExact++;
  }
  const updates = inputs.length;
  assert.equal(html.stream.stats.writes, updates);
  return {
    updates,
    incremental: { exact: updates, html: updates, tokenFallback: stream.stats.fallback,
      htmlFallback: html.stream.stats.fallback },
    opentui, svelte,
    lovia: { html: loviaExact, fallbacks: lovia.fallbacks },
  };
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

function pair(inputs, name, make, html, exact) {
  const arms = { incremental: html ? incrementalHtml : createIncrementalLexer, [name]: make };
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

const output = {};
for (const { id, chunks } of cases()) {
  let text = '';
  const inputs = chunks.map((s) => (text += s));
  const parity = audit(id, inputs);
  const row = { parity };
  console.log(id, JSON.stringify(parity));
  if (checkOnly) continue;
  row.tokens = pair(inputs, 'opentui', openTuiTokens, false, parity.opentui.exact);
  row.html = pair(inputs, 'lovia', loviaHtml, true, parity.lovia.html);
  row.svelteTokens = pair(inputs, 'svelte', svelteTokens, false, parity.svelte.exact);
  row.svelteHtml = pair(inputs, 'svelte', svelteHtml, true, parity.svelte.html);
  console.log('tokens', row.tokens.stats, 'HTML', row.html.stats);
  output[id] = row;
}
if (!checkOnly) {
  const info = { node: process.version, cpu: cpus()[0].model,
    marked: JSON.parse(readFileSync('node_modules/marked/package.json', 'utf8')).version,
    revisions, warmups, rounds };
  mkdirSync('results', { recursive: true });
  writeFileSync('results/field.json', JSON.stringify({ info, output }) + '\n');
}
