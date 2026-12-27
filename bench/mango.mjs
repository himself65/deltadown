// Full-source tests. Keep links reconstruction separate from native HTML.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { isDeepStrictEqual as same } from 'node:util';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { cases } from '../fixtures/cases.ts';
import { html, payload, revisions, tokens } from './baselines/mango.mjs';
import { auditHtml, pair, writeResults } from './snapshot.mjs';
import { fingerprint } from './fingerprint.mjs';

const mode = process.argv[2];
assert.ok([undefined, '--check', '--report'].includes(mode));
const keys = ['html', 'tokens', 'payload'];
const controls = { html, tokens, payload };
const replay = mode === '--report' && JSON.parse(readFileSync('results/mango.json', 'utf8'));
if (replay) {
  assert.deepEqual(replay.info.fingerprint, fingerprint);
  assert.deepEqual(replay.info.revisions, revisions);
}

function audit(id, inputs) {
  const { mango } = auditHtml(id, inputs, { mango: html() });
  const original = payload();
  const adapted = tokens();
  const ours = createIncrementalLexer();
  const history = [];
  const misses = { html: mango.mismatches, tokens: [], payload: [] };
  const full = {};
  for (const [i, source] of inputs.entries()) {
    const ref = marked.lexer(source);
    const candidate = ours.update(source);
    assert.deepStrictEqual(candidate, ref, id + ' prefix ' + (i + 1));
    const items = original.update(source);
    const list = adapted.update(source);
    const reason = original.lexer.lastStats.fullReason;
    if (reason) full[reason] = (full[reason] ?? 0) + 1;
    history.push({ items, list, ref, candidate });
    if (!same(items, Array.from(ref))) misses.payload.push(i);
    if (!same(list, ref)) misses.tokens.push(i);
  }
  for (const [i, { items, list, ref, candidate }] of history.entries()) {
    assert.deepStrictEqual(candidate, ref);
    if (!same(items, Array.from(ref)) && !misses.payload.includes(i)) misses.payload.push(i);
    if (!same(list, ref) && !misses.tokens.includes(i)) misses.tokens.push(i);
  }
  return { updates: inputs.length, misses, full };
}

const output = {};
const totals = { updates: 0 };
for (const { id, chunks } of cases()) {
  let source = '';
  const inputs = chunks.map((part) => (source += part));
  const parity = audit(id, inputs);
  totals.updates += parity.updates;
  const doc = { parity };
  for (const key of keys) {
    const stats = totals[key] ??= { exact: 0, eligible: 0, wins: 0 };
    stats.exact += parity.updates - parity.misses[key].length;
    if (parity.misses[key].length) continue;
    stats.eligible++;
    if (mode === '--check') continue;
    const result = replay ? replay.output[id][key]
      : pair(inputs, 'mango', controls[key], key === 'html', parity.updates);
    assert.ok(result.equivalent);
    if (result.stats.pairedSpeedup > 1) stats.wins++;
    doc[key] = result;
  }
  if (replay) assert.deepEqual(doc, replay.output[id]);
  output[id] = doc;
}
console.log(totals);
if (mode !== '--check') {
  if (replay) assert.deepEqual(replay.totals, totals);
  else writeResults('mango', revisions, totals, output);
  const { info } = replay || JSON.parse(readFileSync('results/mango.json', 'utf8'));
  const lines = [
    '# MangoStudio on the same Marked engine', '',
    '[Method and upstream](../bench/baselines/mango.md) · [Raw samples](mango.json) · [Driver](../bench/mango.mjs)', '',
    info.node + ' · ' + info.cpu + ' · Marked ' + info.marked + ' · ' + info.warmups + ' warmups · ' +
      info.rounds + ' alternating pairs per eligible document and output.', '',
    'Both implementations receive the same full prefix. MangoStudio uses the benchmark’s version of Marked. ' +
      'Only the adapted token comparison rebuilds links. Payload timing omits links for MangoStudio alone and is excluded from full-output wins.', '',
    '| Output | Matching prefixes | Eligible documents | Faster medians for marked-incremental |',
    '| --- | ---: | ---: | ---: |',
  ];
  const labels = { html: 'Complete HTML', tokens: 'Adapted complete tokens', payload: 'Payload only (diagnostic)' };
  for (const key of keys) {
    const a = totals[key];
    lines.push('| ' + labels[key] + ' | ' + a.exact + '/' + totals.updates + ' | ' +
      a.eligible + '/' + Object.keys(output).length + ' | ' + a.wins + '/' + a.eligible + ' |');
  }
  for (const key of keys) {
    lines.push('', '## ' + labels[key], '',
      'The first number is marked-incremental and the second is MangoStudio. Ratios are median paired MangoStudio time divided by this library’s time. ' +
      'A dash excludes a document and the last column gives its first differing write, starting at one.', '',
      '| Input | Wall ms | CPU ms | Write p95 µs | Ratio | Pairs won | First mismatch |',
      '| --- | ---: | ---: | ---: | ---: | ---: | ---: |');
    for (const [id, doc] of Object.entries(output)) {
      const stat = doc[key]?.stats;
      if (!stat) {
        lines.push('| ' + id + ' | — | — | — | — | — | ' + (doc.parity.misses[key][0] + 1) + ' |');
        continue;
      }
      const values = (field, scale = 1) => ['incremental', 'mango'].map((k) =>
        (stat[k][field] * scale).toFixed(3)).join(' / ');
      lines.push('| ' + [id, values('wallMs'), values('cpuMs'), values('p95Ms', 1000),
        stat.pairedSpeedup.toFixed(3) + '×', stat.incrementalWins + '/' + info.rounds, '—'].join(' | ') + ' |');
    }
  }
  writeFileSync('results/mango.md', lines.join('\n') + '\n');
}
