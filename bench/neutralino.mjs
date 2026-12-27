// Both arms receive deltas and assemble the complete raw HTML in the timer.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { marked } from 'marked';
import { cases } from '../fixtures/cases.ts';
import { neutralino, revisions } from './baselines/neutralino.mjs';
import { fingerprint } from './fingerprint.mjs';
import { incrementalHtml, pair, writeResults } from './snapshot.mjs';

function candidate() {
  const renderer = incrementalHtml();
  let source = '';
  return { update: (chunk) => renderer.update(source += chunk) };
}

const mode = process.argv[2];
assert.ok([undefined, '--check', '--report'].includes(mode));
const read = () => JSON.parse(readFileSync('results/neutralino.json', 'utf8'));
const replay = mode === '--report' && read();
if (replay) {
  assert.deepEqual(replay.info.fingerprint, fingerprint);
  assert.deepEqual(replay.info.revisions, revisions);
}

const totals = { updates: 0, exact: 0, eligible: 0, wins: 0 };
const output = {};
for (const { id, chunks } of cases()) {
  const current = candidate();
  const control = neutralino();
  const mismatches = [];
  let source = '';
  for (const [index, chunk] of chunks.entries()) {
    const expected = marked.parse(source += chunk);
    assert.equal(current.update(chunk), expected, id + ' at ' + (index + 1));
    if (control.update(chunk) !== expected) mismatches.push(index);
  }
  const updates = chunks.length;
  totals.updates += updates;
  totals.exact += updates - mismatches.length;
  const doc = { parity: { updates, mismatches, fallbacks: control.stream.fallbacks } };
  if (!mismatches.length) {
    totals.eligible++;
    if (mode !== '--check') {
      doc.html = replay ? replay.output[id].html :
        pair(chunks, 'neutralino', neutralino, true, updates, candidate);
      if (doc.html.stats.pairedSpeedup > 1) totals.wins++;
    }
  }
  if (replay) assert.deepEqual(doc, replay.output[id]);
  output[id] = doc;
}
console.log(totals);
if (mode !== '--check') {
  if (replay) assert.deepEqual(totals, replay.totals);
  else writeResults('neutralino', revisions, totals, output);
  const { info } = read();
  const lines = [
    '# Neutralino Python streaming HTML', '',
    '[Upstream and method](../bench/baselines/neutralino.md) · [Raw samples](neutralino.json) · [Driver](../bench/neutralino.mjs)', '',
    info.node + ' · ' + info.cpu + ' · Marked ' + info.marked + ' · ' + info.warmups + ' warmups · ' +
      info.rounds + ' alternating pairs per eligible document.', '',
    'Both arms consume deltas and return complete HTML. The upstream port matched ' + totals.exact + '/' + totals.updates +
      ' prefixes. This library matched all prefixes and had a lower paired median on ' + totals.wins + '/' +
      totals.eligible + ' eligible documents. Each pair shows marked-incremental first. The ratio is the median of ' +
      'control time divided by candidate time per round. Mismatches exclude the document. Write numbers start at one.', '',
    '| Input | Updates | Raw fallbacks | Wall ms | CPU ms | Write p95 µs | Ratio | Pairs won | First mismatch |',
    '| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |',
  ];
  for (const [id, { parity: p, html }] of Object.entries(output)) {
    const a = [id, p.updates, p.fallbacks];
    if (html) {
      const values = (field, scale = 1) => [html.stats.incremental, html.stats.neutralino]
        .map((s) => (s[field] * scale).toFixed(3)).join(' / ');
      a.push(values('wallMs'), values('cpuMs'), values('p95Ms', 1000), html.stats.pairedSpeedup.toFixed(3) + '×',
        html.stats.incrementalWins + '/' + info.rounds, '—');
    } else a.push('—', '—', '—', '—', '—', p.mismatches[0] + 1);
    lines.push('| ' + a.join(' | ') + ' |');
  }
  writeFileSync('results/neutralino.md', lines.join('\n') + '\n');
}
