// Measure Flowdown's own engine separately from a composition with Marked.
import { cases } from '../fixtures/cases.ts';
import { flowdownHtml, flowdownStockHtml, revisions } from './baselines/flowdown.mjs';
import { auditHtml, pair, writeResults } from './snapshot.mjs';

const checkOnly = process.argv.includes('--check');
const output = {};
const totals = { documents: 0, updates: 0, flowdownHtml: 0, flowdownStockHtml: 0 };
for (const { id, chunks } of cases()) {
  let text = '';
  const inputs = chunks.map((s) => (text += s));
  const updates = inputs.length;
  const { htmlFallback, flowdown, flowdownStock } = auditHtml(id, inputs, {
    flowdown: flowdownHtml(),
    flowdownStock: flowdownStockHtml(),
  });
  const parity = { updates, incremental: { html: updates, htmlFallback }, flowdown, flowdownStock };
  totals.documents++;
  totals.updates += updates;
  totals.flowdownHtml += flowdown.html;
  totals.flowdownStockHtml += flowdownStock.html;
  console.log(id, JSON.stringify({ updates, native: flowdown.html, stock: flowdownStock.html }));
  if (checkOnly) continue;
  const native = pair(inputs, 'flowdown', flowdownHtml, true, flowdown.html);
  const stock = pair(inputs, 'flowdownStock', flowdownStockHtml, true, flowdownStock.html);
  output[id] = { parity, native, stock };
  console.log(id, 'native', native.stats, 'stock', stock.stats);
}
console.log('Parity', JSON.stringify(totals));
if (!checkOnly) writeResults('flowdown', revisions, totals, output);
