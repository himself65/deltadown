// node bench/ai-shapes/growth.mjs [path/to/dist/index.js] [ai|hostile] [--ci] [--json]
// Count input to Marked, including recursive inline jobs. This is a
// cumulative ratio per document, independent of wall time.
import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { parseArgs } from 'node:util';
import { Lexer, Marked, marked } from 'marked';
import { shapes } from './patterns.mjs';

const {
  positionals,
  values: { ci, json },
} = parseArgs({
  options: { json: { type: 'boolean', default: false }, ci: { type: 'boolean', default: false } },
  allowPositionals: true,
});
const group = ['ai', 'hostile'].includes(positionals.at(-1)) ? positionals.pop() : 'ai';
if (positionals.length > 1 || (ci && group !== 'ai')) {
  throw new Error('Expected [path/to/dist/index.js] [ai|hostile] with --ci available for ai only');
}
const lib = positionals.length
  ? pathToFileURL(resolve(positionals[0]))
  : new URL('../../dist/index.js', import.meta.url);
const { createIncrementalLexer } = await import(lib);

// Only CI permits these existing growth cases. Keep improved cases green
// and fail on any new case even if the total number of failures falls.
const known = new Set([
  'one paragraph, line breaks and bold',
  'raw JSON without a fence',
  'log lines [INFO]: in prose',
  'thinking tag, then prose',
  'numbered steps, nested bullets',
  'numbered steps, nested bullets, loose',
  'one long Chinese paragraph',
]);

const cases = shapes.filter(([kind]) => kind === group);
const names = new Set(cases.map(([, name]) => name));
assert.equal(names.size, group === 'ai' ? 42 : 116);
assert.equal(names.size, cases.length);
if (ci) {
  for (const name of known) assert.ok(names.has(name), name);
}

const step = 16;
let counting = false;
let blocks = 0;
let inlines = 0;
let checked = 0;

function reread(name, make, length) {
  const text = make(length).slice(0, length);
  assert.equal(text.length, length, name);
  const stream = createIncrementalLexer();
  const parser = group === 'ai' ? new Marked(createIncrementalLexer().extension) : undefined;
  const before = blocks + inlines;
  for (let i = 0; i < length; i += step) {
    counting = true;
    const tokens = stream.write(text.slice(i, i + step));
    counting = false;
    if (parser) {
      const prefix = text.slice(0, i + step);
      const expected = marked.lexer(prefix);
      const label = `${name} (${i + step}/${length})`;
      assert.deepStrictEqual(tokens.links, expected.links, label);
      assert.deepStrictEqual(tokens, expected, label);
      assert.equal(parser.parse(prefix), marked.parse(prefix), label);
      checked++;
    }
  }
  return (blocks + inlines - before) / length;
}

// A bundled second copy of Marked can bypass the installed prototypes.
// Check both counters across the suite. Individual optimized shapes can
// legitimately avoid Marked altogether.
const { lex, inlineTokens } = Lexer.prototype;
Lexer.prototype.lex = function (src) {
  if (counting) blocks += src.length;
  return lex.call(this, src);
};
Lexer.prototype.inlineTokens = function (src, tokens) {
  if (counting) inlines += src.length;
  return inlineTokens.call(this, src, tokens);
};
const rows = [];
try {
  for (const [, name, make] of cases) {
    const short = reread(name, make, 2048);
    const long = reread(name, make, 8192);
    rows.push({ name, short, long, grows: long >= 6 && long > 1.5 * short });
  }
} finally {
  Object.assign(Lexer.prototype, { lex, inlineTokens });
}
assert.ok(blocks > 0 && inlines > 0, 'Expected block and inline calls on the shared Marked lexer');
if (group === 'ai') assert.equal(checked, 26_880);

const growing = rows.filter((row) => row.grows).sort((a, b) => b.long - a.long);
if (json) {
  console.log(JSON.stringify({ group, node: process.version, step, checked, rows }, null, 2));
} else {
  console.log(
    `${rows.length - growing.length} of ${rows.length} shapes stay steady. Times each character is read, at 2,048 and 8,192 characters:`,
  );
  for (const { name, short, long } of growing) {
    console.log(
      `  ${name.replaceAll('\n', '\\n').padEnd(44)} ${short.toFixed(1).padStart(7)} ${long.toFixed(1).padStart(7)}`,
    );
  }
}
if (group === 'ai') {
  const failures = growing.filter(({ name }) => !ci || !known.has(name));
  if (failures.length) {
    if (ci)
      console.error(
        'Growth outside the CI baseline',
        failures.map(({ name }) => name),
      );
    process.exitCode = 1;
  }
}
