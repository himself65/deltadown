import assert from 'node:assert/strict';
import { cases } from '../fixtures/cases.ts';
import { fresh, shared, revisions } from './baselines/projection.mjs';
import { auditHtml, pair, writeResults } from './snapshot.mjs';

const checkOnly = process.argv.includes('--check');
const output = {};
const totals = { updates: 0, shared: 0, fresh: 0 };
for (const { id, chunks } of cases()) {
  let source = '';
  const inputs = chunks.map((chunk) => (source += chunk));
  const updates = inputs.length;
  // Separate audits prevent the two controls from warming one another.
  const { fresh: empty, htmlFallback } = auditHtml(id, inputs, { fresh: fresh() });
  const { shared: primed } = auditHtml(id, inputs, { shared: shared() });
  const parity = { updates, incremental: { html: updates, htmlFallback }, fresh: empty, shared: primed };
  totals.updates += updates;
  totals.shared += primed.html;
  totals.fresh += empty.html;
  assert.equal(primed.html, empty.html, 'Check cache-dependent output on ' + id);
  console.log(id, updates, primed.html);
  if (checkOnly) continue;
  output[id] = {
    parity,
    shared: pair(inputs, 'shared', shared, true, primed.html),
    fresh: pair(inputs, 'fresh', fresh, true, empty.html),
  };
}
console.log(totals);
if (!checkOnly) writeResults('projection', revisions, totals, output);
