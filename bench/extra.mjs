// One additional snapshot control per output contract. See baselines/extra.md.
import assert from 'node:assert/strict';
import { isDeepStrictEqual as same } from 'node:util';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { cases } from '../fixtures/cases.ts';
import { duyaTokens, keryxHtml, revisions } from './baselines/extra.mjs';
import { auditHtml, pair, writeResults } from './snapshot.mjs';

const checkOnly = process.argv.includes('--check');

function audit(id, inputs) {
  const stream = createIncrementalLexer();
  const lexer = duyaTokens();
  const duya = { exact: 0, payload: 0, links: 0, full: 0, references: 0, mismatches: [] };
  for (const [i, source] of inputs.entries()) {
    const ref = marked.lexer(source);
    assert.deepStrictEqual(stream.update(source), ref, id + ' tokens at ' + i);
    const tokens = lexer.update(source);
    if (same(tokens, ref)) duya.exact++;
    else duya.mismatches.push(i);
    if (same(Array.from(tokens), Array.from(ref))) duya.payload++;
    if (same(tokens.links, ref.links)) duya.links++;
    if (lexer.lastUpdate.mode === 'full') duya.full++;
    if (lexer.lastUpdate.reason === 'references') duya.references++;
  }
  const renderer = keryxHtml();
  const { htmlFallback, keryx } = auditHtml(id, inputs, { keryx: renderer });
  const updates = inputs.length;
  return {
    updates,
    incremental: { exact: updates, html: updates, tokenFallback: stream.stats.fallback, htmlFallback },
    duya,
    keryx: { ...keryx, resets: renderer.resets },
  };
}

const output = {};
const totals = { documents: 0, updates: 0, duyaExact: 0, duyaLinks: 0, keryxHtml: 0 };
for (const { id, chunks } of cases()) {
  let text = '';
  const inputs = chunks.map((s) => (text += s));
  const parity = audit(id, inputs);
  totals.documents++;
  totals.updates += parity.updates;
  totals.duyaExact += parity.duya.exact;
  totals.duyaLinks += parity.duya.links;
  totals.keryxHtml += parity.keryx.html;
  console.log(id, JSON.stringify(parity));
  if (checkOnly) continue;
  const tokens = pair(inputs, 'duya', duyaTokens, false, parity.duya.exact);
  const html = pair(inputs, 'keryx', keryxHtml, true, parity.keryx.html);
  output[id] = { parity, tokens, html };
  console.log(id, 'tokens', tokens.stats, 'HTML', html.stats);
}
console.log('Parity', JSON.stringify(totals));
if (!checkOnly) writeResults('extra', revisions, totals, output);
