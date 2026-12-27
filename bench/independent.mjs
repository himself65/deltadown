// Run from the project root after npm run bench:setup.
// node bench/independent.mjs [--check]   (--check stops before timing)
import assert from 'node:assert/strict';
import { cpus } from 'node:os';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { create } from './baselines/vecto-main.mjs';
import { docs, targets, seeds, split } from './replies.mjs';
import { fingerprint, scheduleHash } from './fingerprint.mjs';

const warmups = 6;
const rounds = 16;
const batch = 4;
let sink = 0;

function verify(chunks) {
  let text = '';
  const ours = createIncrementalLexer();
  const theirs = create();
  let degraded = 0;
  for (const chunk of chunks) {
    text += chunk;
    const expected = marked.lexer(text);
    assert.deepStrictEqual(ours.write(chunk), expected);
    assert.deepStrictEqual(theirs.write(chunk), expected);
    if (theirs.degradedReason) degraded++;
  }
  assert.deepStrictEqual(ours.end(), theirs.end());
  return { writes: chunks.length, fallback: ours.stats.fallback, plainJobs: ours.stats.plainJobs, degraded };
}

function timed(make, chunks) {
  const streams = Array.from({ length: batch }, () => make());
  const start = performance.now();
  for (const stream of streams) {
    for (const chunk of chunks) sink += stream.write(chunk).length;
  }
  return (performance.now() - start) / batch;
}

function paired(chunks, seed) {
  const ratios = [];
  const ms = [];
  for (let r = -warmups; r < rounds; r++) {
    const reverse = (seed + r) % 2;
    const pair = reverse ? [create, createIncrementalLexer] : [createIncrementalLexer, create];
    const times = pair.map((make) => timed(make, chunks));
    if (r < 0) continue;
    if (reverse) times.reverse();
    ratios.push(times[1] / times[0]);
    ms.push(times);
  }
  return { ratios, ms };
}

function median(values) {
  const x = values.toSorted((a, b) => a - b);
  return (x[x.length / 2 - 1] + x[x.length / 2]) / 2;
}

const checkOnly = process.argv.includes('--check');
const inputs = {};
const rows = [];
const summary = [];
for (const [doc, blocks] of Object.entries(docs)) {
  const src = blocks.join('\n\n');
  for (const target of targets) {
    const ratios = [];
    const schedules = inputs[doc + '-' + target] = [];
    for (const seed of seeds) {
      const chunks = split(src, target, seed);
      schedules.push(chunks);
      const counts = verify(chunks);
      const row = { doc, target, seed, ...counts };
      if (!checkOnly) {
        const pair = paired(chunks, seed);
        ratios.push(...pair.ratios);
        row.ms = pair.ms;
      }
      rows.push(row);
    }
    if (ratios.length) summary.push({ doc, target, paired: median(ratios),
      wins: ratios.filter((x) => x > 1).length, above120: ratios.filter((x) => x > 1.2).length });
  }
}
const info = { fingerprint, scheduleHash: scheduleHash(inputs),
  node: process.version, cpu: cpus()[0].model, marked: JSON.parse(readFileSync('node_modules/marked/package.json', 'utf8')).version,
  vecto: '571430d', targets, seeds, warmups, rounds, batch, order: ['incremental', 'vecto-main'] };
const prefixes = rows.reduce((s, r) => s + r.writes, 0);
console.log('Independent prefixes verified', prefixes);
if (!checkOnly) {
  mkdirSync('results', { recursive: true });
  const data = { info, prefixes, summary, rows, sink };
  writeFileSync('results/independent.json', JSON.stringify(data, null, 2) + '\n');
  for (const { doc, target, paired, wins, above120 } of summary)
    console.log(doc, target, paired.toFixed(3), wins, above120);
}
