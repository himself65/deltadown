// Compare full-source token snapshots. HTML is an untimed check only.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { isDeepStrictEqual as same } from 'node:util';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { cases } from '../fixtures/cases.ts';
import { irisTokens, revisions } from './baselines/iris.mjs';
import { fingerprint } from './fingerprint.mjs';
import { pair, writeResults } from './snapshot.mjs';

function countReuse(before, after, reuse) {
  for (let i = 0; i < before.ref.length && i < after.ref.length; i++) {
    const a = before.ref[i];
    const b = after.ref[i];
    if (a.type === 'space') continue;
    if (a.raw === b.raw && same(a, b)) {
      reuse.blocks.equal++;
      for (const key of ['incremental', 'iris']) {
        if (before[key][i] === after[key][i]) reuse.blocks[key]++;
      }
    }
    if (a.type !== 'table' || b.type !== 'table' || a.raw === b.raw) continue;
    for (let j = 0; j < a.rows.length && j < b.rows.length; j++) {
      if (!same(a.rows[j], b.rows[j])) continue;
      reuse.rows.equal++;
      for (const key of ['incremental', 'iris']) {
        if (before[key][i].rows[j] === after[key][i].rows[j]) reuse.rows[key]++;
      }
    }
  }
}

function audit(id, inputs) {
  const stream = createIncrementalLexer();
  const iris = { exact: 0, payload: 0, links: 0, html: 0,
    mismatches: [], htmlMismatches: [], lexCalls: 0, full: 0, lexUnits: 0 };
  let normalized;
  const adapter = irisTokens((text) => {
    iris.lexCalls++;
    iris.lexUnits += text.length;
    if (text === normalized) iris.full++;
  });
  const history = [];
  for (const [i, source] of inputs.entries()) {
    const ref = marked.lexer(source);
    const incremental = stream.update(source);
    assert.deepStrictEqual(incremental, ref, id + ' tokens at ' + i);
    normalized = source.replace(/\r\n?/g, '\n');
    const tokens = adapter.update(source);
    const expected = marked.parse(source);
    assert.equal(marked.parser(incremental), expected, id + ' HTML at ' + i);
    if (marked.parser(tokens) === expected) iris.html++;
    else iris.htmlMismatches.push(i);
    if (same(Array.from(tokens), Array.from(ref))) iris.payload++;
    if (same(tokens.links, ref.links)) iris.links++;
    history.push({ ref, incremental, iris: tokens, exact: same(tokens, ref) });
  }
  // Revisit every snapshot after the final update to catch in-place changes.
  const counts = () => ({ equal: 0, incremental: 0, iris: 0 });
  const reuse = { blocks: counts(), rows: counts() };
  for (const [i, current] of history.entries()) {
    assert.deepStrictEqual(current.incremental, current.ref, id + ' saved tokens at ' + i);
    if (!current.exact || !same(current.iris, current.ref)) {
      iris.mismatches.push(i);
      continue;
    }
    iris.exact++;
    if (i && iris.mismatches.at(-1) !== i - 1) countReuse(history[i - 1], current, reuse);
  }
  const updates = inputs.length;
  const { writes, full, lexCalls, lexUnits, fallback } = stream.stats;
  assert.equal(writes, updates);
  return { updates, incremental: { exact: updates, full, lexCalls, lexUnits, fallback }, iris, reuse };
}

function report({ info, totals, output }) {
  const { documents, updates, eligible, wins } = totals;
  const lines = [
    '# Iris token snapshots', '',
    '[Adapter and upstream](../bench/baselines/iris.md) · [Driver](../bench/iris.mjs) · [Samples](iris.json)', '',
    'Node ' + info.node + ' · ' + info.cpu + ' · Marked ' + info.marked + ' · ' + info.warmups +
      ' warmups · ' + info.rounds + ' measured pairs per eligible document.', '',
    'Both arms took full source prefixes. The Iris adapter restores omitted whitespace tokens from block offsets. ' +
      'Both use stock Marked ' + info.marked + '. Iris declares ^15.0.12 upstream. This measures adapted token output only.', '',
    'marked-incremental matched ' + updates + '/' + updates + ' prefixes. Iris matched ' + totals.exact +
      '/' + updates + ' including links and retained snapshots. ' + eligible + '/' + documents +
      ' documents qualified for timing. The median paired ratio favored marked-incremental on ' + wins + '/' + eligible + '.', '',
    '## Parity and identity', '',
    'The HTML check renders the tokens with stock Marked outside timing. First differing writes start at one. ' +
      'Reuse columns count identical objects for marked-incremental and Iris, then the number of unchanged values. ' +
      'Rows count only tables whose source changed. Both adjacent snapshots must match Marked.', '',
    '| Document | Iris exact | Iris HTML | First mismatch | Blocks | Rows |',
    '| --- | ---: | ---: | ---: | ---: | ---: |',
  ];
  const identity = (v) => [v.incremental, v.iris, v.equal].join(' / ');
  for (const [id, { parity }] of Object.entries(output)) {
    const { iris, reuse, updates } = parity;
    const first = Math.min(iris.mismatches[0] ?? Infinity, iris.htmlMismatches[0] ?? Infinity);
    lines.push('| ' + [id, iris.exact + '/' + updates, iris.html + '/' + updates,
      Number.isFinite(first) ? first + 1 : '—', identity(reuse.blocks), identity(reuse.rows)].join(' | ') + ' |');
  }
  lines.push('', '## Eligible documents', '',
    'Each timing column shows marked-incremental first and the Iris adapter second. Wall and process CPU are medians per stream. ' +
    'The p95 pools measured updates. Ratios are the median of paired Iris wall times divided by marked-incremental times. ' +
    'Values below 1× favor Iris. Wins count pairs above 1×.', '',
    '| Document | Wall ms | CPU ms | Write p95 µs | Ratio | Wins |',
    '| --- | ---: | ---: | ---: | ---: | ---: |');
  for (const [id, { tokens }] of Object.entries(output)) {
    if (!tokens) continue;
    const { incremental, iris, pairedSpeedup, incrementalWins } = tokens.stats;
    const values = (field, scale = 1) => [incremental, iris].map((arm) =>
      (arm[field] * scale).toFixed(3)).join(' / ');
    lines.push('| ' + [id, values('wallMs'), values('cpuMs'), values('p95Ms', 1000),
      pairedSpeedup.toFixed(3) + '×', incrementalWins + '/' + info.rounds].join(' | ') + ' |');
  }
  writeFileSync('results/iris.md', lines.join('\n') + '\n');
}

const [, , mode, only, ...extra] = process.argv;
const checkOnly = mode === '--check';
assert.ok((!mode || checkOnly || mode === '--report') && (!only || checkOnly) && !extra.length,
  'Usage: node bench/iris.mjs [--check [document] | --report]');
const read = () => JSON.parse(readFileSync('results/iris.json', 'utf8'));
const replay = mode === '--report' && read();
if (replay) {
  assert.deepEqual(replay.info.fingerprint, fingerprint);
  assert.deepEqual(replay.info.revisions, revisions);
}
const output = {};
const totals = { documents: 0, updates: 0, exact: 0, html: 0, eligible: 0 };
if (!checkOnly) totals.wins = 0;
for (const { id, chunks } of cases()) {
  if (only && only !== id) continue;
  let text = '';
  const inputs = chunks.map((chunk) => (text += chunk));
  const parity = audit(id, inputs);
  const doc = output[id] = { parity };
  const { iris, updates } = parity;
  totals.documents++;
  totals.updates += updates;
  totals.exact += iris.exact;
  totals.html += iris.html;
  console.log(id, JSON.stringify(parity));
  if (iris.exact !== updates || iris.html !== updates) continue;
  totals.eligible++;
  if (checkOnly) continue;
  doc.tokens = replay ? replay.output[id].tokens : pair(inputs, 'iris', irisTokens, false, iris.exact);
  assert.ok(doc.tokens.equivalent);
  if (doc.tokens.stats.pairedSpeedup > 1) totals.wins++;
  console.log(id, doc.tokens.stats);
}
assert.ok(totals.documents, 'Unknown document ' + only);
console.log('Totals', JSON.stringify(totals));
if (replay) {
  assert.deepEqual(replay.output, output);
  assert.deepEqual(replay.totals, totals);
  report(replay);
} else if (!checkOnly) {
  writeResults('iris', revisions, totals, output);
  report(read());
}
