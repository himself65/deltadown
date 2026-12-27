import { fingerprint } from './fingerprint.mjs';
import { isDeepStrictEqual as same } from 'node:util';
import assert from 'node:assert/strict';
import { marked, Lexer } from 'marked';
import { arms } from './arms.mjs';
import { cases } from '../fixtures/cases.ts';
import { writeFileSync, mkdirSync } from 'node:fs';

const targets = process.argv.slice(2);
const results = {};
const realLex = Lexer.prototype.lex;
function identity(row, prior, current, expected, next) {
  for (let i = 0; i < Math.min(expected.length, next.length); i++) {
    const t = expected[i],
      after = next[i];
    if (t.type === 'space') continue;
    if (t.type === 'paragraph' && after.type === 'paragraph' && t.raw !== after.raw) {
      for (let j = 0; j < Math.min(t.tokens.length, after.tokens.length); j++) {
        if (!same(t.tokens[j], after.tokens[j])) continue;
        row.equalInline++;
        const a = prior[i]?.tokens?.[j];
        if (a && a === current[i]?.tokens?.[j]) row.sameInline++;
      }
    }
    if (t.type === 'table' && after.type === 'table') {
      for (let j = 0; j < t.rows.length && j < after.rows.length; j++) {
        if (!same(t.rows[j], after.rows[j])) continue;
        row.equalRows++;
        const a = prior[i]?.rows?.[j],
          b = current[i]?.rows?.[j];
        if (a && b === a) row.sameRows++;
      }
    }
    if (t.raw === after.raw && same(t, after)) {
      row.equalBlocks++;
      if (prior[i] && current[i] === prior[i]) row.sameBlocks++;
    }
  }
}
for (const { id, chunks } of cases()) {
  if (targets.length && !targets.includes(id)) continue;
  let prefix = '';
  const inputs = chunks.map((c) => (prefix += c));
  const normalized = inputs.map((s) => s.replace(/\r\n?/g, '\n'));
  const refs = inputs.map((s) => marked.lexer(s));
  const blocks = inputs.map((s) => arms.split().write(s));
  results[id] = {};
  for (const [name, create] of Object.entries(arms)) {
    const stream = await create();
    const row = (results[id][name] = {
      updates: chunks.length,
      exact: 0,
      payload: 0,
      links: 0,
      equalBlocks: 0,
      sameBlocks: 0,
      equalInline: 0,
      sameInline: 0,
      equalRows: 0,
      sameRows: 0,
      fullInputs: 0,
      lexUnits: 0,
    });
    let last;
    let fullCalls = 0;
    for (const [i, chunk] of chunks.entries()) {
      let sawFull = false,
        value;
      // This instrument is active only in the audit process.
      Lexer.prototype.lex = function (text) {
        row.lexUnits += text.length;
        if (text === inputs[i] || text === normalized[i]) {
          sawFull = true;
          fullCalls++;
        }
        return realLex.call(this, text);
      };
      try {
        value = stream.write(chunk);
      } finally {
        Lexer.prototype.lex = realLex;
      }
      if (sawFull) row.fullInputs++;
      if (name === 'split') {
        if (same(value, blocks[i])) row.rawExact = (row.rawExact ?? 0) + 1;
      } else {
        const ref = refs[i];
        if (same(value, ref)) row.exact++;
        if (same(Array.from(value), Array.from(ref))) row.payload++;
        if (same(value.links, ref.links)) row.links++;
        if (name === 'incremental' && row.exact !== i + 1)
          assert.deepStrictEqual(value, ref, id + ' prefix ' + i);
        if (i) identity(row, last, value, refs[i - 1], ref);
      }
      last = value;
    }
    if (name === 'split' || name === 'qwen-cli') {
      row.lexUnits = row.fullInputs = null; // Different entry point or isolated ESM instance
    }
    if (name === 'split') {
      for (const field of [
        'exact',
        'payload',
        'links',
        'equalBlocks',
        'sameBlocks',
        'equalInline',
        'sameInline',
        'equalRows',
        'sameRows',
      ])
        delete row[field];
    } else {
      const final = stream.end?.() ?? last;
      row.finalPayload = same(Array.from(final), Array.from(refs.at(-1)));
      row.finalExact = same(final, refs.at(-1));
      if (name === 'incremental' || name === 'previous') {
        row.stats = stream.stats;
        if (name === 'incremental') row.fingerprint = fingerprint;
        assert.equal(row.lexUnits, stream.stats.lexUnits);
        if (name === 'incremental') assert.equal(stream.stats.full, fullCalls, id);
        row.lexUnits += stream.stats.inlineUnits + (stream.stats.tableUnits ?? 0);
        assert.ok(row.finalExact);
      }
    }
    console.error(id, name, row.exact ?? row.rawExact, row.payload, row.fullInputs, row.sameRows);
  }
}
mkdirSync('results', { recursive: true });
writeFileSync('results/audit.json', JSON.stringify(results, null, 2) + '\n');
