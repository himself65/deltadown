// WebAgent returns block groups for its renderer. Compare adapted token
// snapshots only on documents where every prefix matches stock Marked.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { isDeepStrictEqual as same } from 'node:util';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { cases } from '../fixtures/cases.ts';
import { revisions, webagentTokens } from './baselines/webagent.mjs';
import { pair, writeResults } from './snapshot.mjs';

function audit(id, inputs) {
  const stream = createIncrementalLexer();
  const webagent = {
    exact: 0, payload: 0, links: 0, mismatches: [],
    full: 0, tailUnits: 0, reusedBlocks: 0, mathRelex: 0,
  };
  const adapter = webagentTokens(({ prefixBlockCount, tailLen, mathRelex }) => {
    if (!prefixBlockCount && tailLen) webagent.full++;
    webagent.tailUnits += tailLen;
    webagent.reusedBlocks += prefixBlockCount;
    if (mathRelex) webagent.mathRelex++;
  });
  for (const [i, source] of inputs.entries()) {
    const ref = marked.lexer(source);
    assert.deepStrictEqual(stream.update(source), ref, id + ' tokens at ' + i);
    const tokens = adapter.update(source);
    if (same(tokens, ref)) webagent.exact++;
    else webagent.mismatches.push(i);
    if (same(Array.from(tokens), Array.from(ref))) webagent.payload++;
    if (same(tokens.links, ref.links)) webagent.links++;
  }
  const updates = inputs.length;
  assert.equal(stream.stats.writes, updates);
  const { fallback, full, lexUnits } = stream.stats;
  return { updates, incremental: { exact: updates, tokenFallback: fallback, full, lexUnits }, webagent };
}

function report({ info, totals, output }) {
  const { documents, updates, webagentExact, eligible, incrementalWins } = totals;
  const lines = [
    '# WebAgent token snapshot comparison', '',
    'Both implementations receive the entire source so far. The WebAgent adapter retains tokens for skipped blocks and flattens the groups returned by its internal lexer. Timing includes that conversion. This comparison excludes HTML and DOM work and does not measure the public WebAgent renderer.', '',
    'Node ' + info.node + ' · ' + info.cpu + ' · Marked ' + info.marked + ' · ' + info.warmups + ' warmups · ' + info.rounds + ' measured pairs per eligible document.', '',
    '[Method and pinned source](../bench/baselines/webagent.md) · [Driver](../bench/webagent.mjs) · [Samples](webagent.json)', '',
    'Against stock Marked, marked-incremental matched ' + totals.incrementalExact + '/' + updates + ' prefixes and the WebAgent adapter matched ' + webagentExact + '/' + updates + '. Of the ' + documents + ' documents, ' + eligible + ' qualified for timing. On ' + incrementalWins + ' of those, marked-incremental had a median paired speedup above 1×.', '',
    '## Prefix checks', '',
    'Exact counts include the entire token graph and links. The next two columns check array elements and the links dictionary separately. Write numbers start at one. A single mismatch excludes the entire document from timing.', '',
    '| Document | WebAgent exact | Elements | Links | First differing write |',
    '| --- | ---: | ---: | ---: | ---: |',
  ];
  for (const [id, { parity }] of Object.entries(output)) {
    const { exact, payload, links, mismatches } = parity.webagent;
    const count = (n) => n + '/' + parity.updates;
    lines.push('| ' + [id, count(exact), count(payload), count(links),
      mismatches.length ? mismatches[0] + 1 : '—'].join(' | ') + ' |');
  }
  lines.push('', '## Eligible documents', '',
    'Times in milliseconds show the median wall and process CPU time per stream and the pooled p95 per update. Each time column lists marked-incremental first and the WebAgent adapter second. Speedup is the median of paired adapter wall time divided by marked-incremental wall time. Wins count pairs above 1×. Values below 1× favor the WebAgent adapter.', '',
    '| Document | Wall | CPU | Update p95 | Speedup | Wins |',
    '| --- | ---: | ---: | ---: | ---: | ---: |');
  for (const [id, { tokens }] of Object.entries(output)) {
    if (!tokens) continue;
    const { incremental, webagent, pairedSpeedup, incrementalWins: wins } = tokens.stats;
    const timing = (key) => incremental[key].toFixed(3) + ' / ' + webagent[key].toFixed(3);
    lines.push('| ' + [id, timing('wallMs'), timing('cpuMs'), timing('p95Ms'),
      pairedSpeedup.toFixed(3) + '×', wins + '/' + info.rounds].join(' | ') + ' |');
  }
  lines.push('');
  writeFileSync('results/webagent.md', lines.join('\n'));
}

const [, , mode, only] = process.argv;
const checkOnly = mode === '--check';
assert.ok(!mode || checkOnly, 'Usage: node bench/webagent.mjs [--check [document]]');
const output = {};
const totals = {
  documents: 0, updates: 0, incrementalExact: 0, webagentExact: 0,
  webagentPayload: 0, webagentLinks: 0, eligible: 0,
};
for (const { id, chunks } of cases()) {
  if (only && only !== id) continue;
  let text = '';
  const inputs = chunks.map((s) => (text += s));
  const parity = audit(id, inputs);
  const row = output[id] = { parity };
  totals.documents++;
  totals.updates += parity.updates;
  totals.incrementalExact += parity.incremental.exact;
  totals.webagentExact += parity.webagent.exact;
  totals.webagentPayload += parity.webagent.payload;
  totals.webagentLinks += parity.webagent.links;
  console.log(id, JSON.stringify(parity));
  if (parity.webagent.exact !== parity.updates) continue;
  totals.eligible++;
  if (checkOnly) continue;
  row.tokens = pair(inputs, 'webagent', webagentTokens, false, parity.webagent.exact);
  console.log(id, row.tokens.stats);
}
assert.ok(totals.documents, 'Unknown document ' + only);
totals.incrementalExactRate = totals.incrementalExact / totals.updates;
totals.webagentExactRate = totals.webagentExact / totals.updates;
console.log('Parity', JSON.stringify(totals));
if (!checkOnly) {
  totals.incrementalWins = Object.values(output).filter((r) => r.tokens?.stats.pairedSpeedup > 1).length;
  writeResults('webagent', revisions, totals, output);
  report(JSON.parse(readFileSync('results/webagent.json', 'utf8')));
}
