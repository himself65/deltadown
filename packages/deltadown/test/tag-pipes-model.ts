import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension, isTag } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  row: string;
  width: number;
  ranges: [number, number][];
  masked: string;
  cells: string[];
}

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TagPipesVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

const settings = { tags: { stock: {}, reference: { attributes: ['url'] } } };
const reader = new Marked(createMarkdownExtension(settings));
let prefixes = 0;
let fields = 0;
let spans = 0;
for (const line of rows) {
  const { row, width, ranges, masked, cells } = JSON.parse(line) as Example;
  const tags = ranges.map(([start, end]) => row.slice(start, end));
  // Use positions even when the same mask character occurs literally.
  const expected = row
    .split('')
    .map((u, i) => (u === '|' && ranges.some(([a, b]) => a <= i && i < b) ? 'x' : u));
  assert.equal(masked, expected.join(''), row);

  const header = `|${' h |'.repeat(width)}\n|${' --- |'.repeat(width)}\n`;
  const ordinary = tokenAt(marked.lexer(header + masked), 0, 'table').rows[0];
  assert.ok(ordinary);
  const projected = cells.map((cell) =>
    tags.reduce((s, tag) => s.replaceAll(tag, () => tag.replaceAll('|', 'x')), cell),
  );
  assert.deepStrictEqual(
    ordinary.map((c) => c.text),
    projected,
    row,
  );

  const stream = createIncrementalLexer(settings);
  const parser = new Marked(createIncrementalLexer(settings).extension);
  const history: [TokensList, TokensList][] = [];
  let source = header;
  stream.write(header);
  for (const unit of row.split('')) {
    source += unit;
    const current = stream.write(unit);
    const full = reader.lexer(source);
    assert.deepStrictEqual(current, full, source);
    assert.equal(parser.parse(source), reader.parse(source), source);
    history.push([current, full]);
    prefixes++;
  }
  const table = tokenAt(stream.end(), 0, 'table');
  assert.equal(table.raw, source);
  const first = table.rows[0];
  assert.ok(first);
  assert.deepStrictEqual(
    first.map((c) => c.text),
    cells,
    row,
  );
  assert.deepStrictEqual(
    first.flatMap((c) => c.tokens.filter(isTag).map((t) => t.raw)),
    tags,
    row,
  );
  for (const cell of first) {
    assert.deepStrictEqual(cell.tokens, Lexer.lexInline(cell.text, reader.defaults), row);
    fields++;
  }
  spans += tags.length;
  stream.reset();
  for (const [old, full] of history) assert.deepStrictEqual(old, full, row);
}
assert.deepStrictEqual([rows.length, fields, spans, prefixes], [27, 76, 28, 1107]);
console.log(
  `Lean / JS / configured Marked agree on ${String(rows.length)} rows with ${String(fields)} cells and ${String(spans)} tags. Checked ${String(prefixes)} prefixes.`,
);
