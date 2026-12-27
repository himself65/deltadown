// Additional snapshot controls. Keep the original append benchmark's arm order unchanged.
import assert from 'node:assert/strict';
import { incrementalHtml, pair, writeResults } from './snapshot.mjs';
import { isDeepStrictEqual as same } from 'node:util';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { cases } from '../fixtures/cases.ts';
import { loviaHtml, openTuiTokens, revisions, svelteTokens } from './baselines/field.mjs';

const checkOnly = process.argv.includes('--check');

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
if (!checkOnly) writeResults('field', revisions, undefined, output);
