import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';

interface Example {
  /** All of it stands in a list item. */
  item: boolean;
  /** Text with a quote or with prose that is still open, and how many tokens it has. */
  prose: string;
  tokens: number;
  above: 'paragraph' | 'text' | 'list' | 'table' | 'heading' | 'hr' | 'code';
  raw: string;
  gap: string;
  next: string;
  table: boolean;
  more: string[];
  accepted: boolean;
  changes: boolean;
}

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'InterruptVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

let prefixes = 0;
let projected = 0;
let kept = 0;
let changed = 0;
let quotes = 0;
const cuts = { block: 0, number: 0, table: 0, rejected: 0 };

/** The blocks of an item, before a loose list makes paragraphs of its texts. */
function lexItem(text: string): TokensList {
  const lexer = new Lexer();
  lexer.state.top = false;
  return lexer.lex(text);
}

const wrapItem = (text: string) => `- ${text.replaceAll(/\n(?!\r?\n|$)/g, '\n  ')}`;

function replay(row: Example, newline: string) {
  const { item, prose, tokens, above, raw, gap, next, table, more, accepted, changes } = row;
  const input = (s: string) => s.replaceAll('\n', newline);
  const lex = (s: string) => (item ? lexItem(s) : marked.lexer(s));
  const place = (s: string) => (item ? wrapItem(s) : s);
  const fixed = input(prose + raw + gap);
  let tail = input(next);
  const count = tokens + (gap ? 2 : 1);
  const initial = lex(fixed + tail);
  assert.equal(initial[tokens]?.type, above, fixed + tail);
  assert.equal(initial[tokens].raw, raw, fixed + tail);
  if (gap) assert.deepStrictEqual(initial[tokens + 1], { type: 'space', raw: gap });
  assert.ok(initial[count], fixed + tail);
  assert.equal(initial[count].type === 'table', table, fixed + tail);
  assert.ok((raw + gap).endsWith('\n'));
  // A heading after prose needs its complete line.
  const heading =
    above === 'paragraph' || above === 'text'
      ? /^ {0,3}#{1,6}(?:[ \t].*)?\n/
      : /^ {0,3}#{1,6}[ \t\n]/;
  const block =
    heading.test(next) ||
    /^ {0,3}(?:\x60{3,}[^\x60\n]*\n|~{3}[^\n]*\n|(?:[*+-]|1[.)]) +[*_]{0,3}[^\s|:*_=-])/.test(next);
  const number = !prose && above === 'list' && /^ {0,3}\d{1,9}[.)] +\S/.test(next);
  const grid =
    !prose &&
    above === 'paragraph' &&
    table &&
    !/^(?: {4}| {0,3}(?:[\t[<]|(?:[*+-]|\d{1,9}[.)])[ \t]))/.test(next) &&
    /^[^\n]+\n {0,3}\|?(?:[:\- ]*\|)+[:\- ]*\n/.test(next);
  assert.equal(accepted, block || number || grid, fixed + tail);
  cuts[block ? 'block' : number ? 'number' : grid ? 'table' : 'rejected']++;

  const stream = createIncrementalLexer();
  const rendered = createIncrementalLexer();
  const parser = new Marked(rendered.extension);
  const history: [TokensList, TokensList, TokensList][] = [];
  let previous: TokensList | undefined;
  let written = '';
  for (const [i, delta] of ['', ...more].entries()) {
    if (i) tail += input(delta);
    const blocks = lex(fixed + tail);
    const source = place(fixed + tail);
    const full = marked.lexer(source);
    const before = stream.stats;
    const actual = stream.write(source.slice(written.length));
    assert.deepStrictEqual(actual, full, source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([actual, rendered.end(), full]);
    written = source;
    prefixes++;
    if (accepted) {
      // Check both parser premises against stock Marked at every prefix.
      const joined = lex(tail);
      joined.unshift(...initial.slice(0, count));
      assert.deepStrictEqual(joined, blocks, source);
      projected++;
      if (previous && !(item && stream.stats.full > before.full)) {
        // A loose list shows copies of the texts in its items.
        if (!item)
          for (let j = 0; j < count; j++) assert.strictEqual(actual[j], previous[j], source);
        if (i === 1) {
          // Reconciliation could preserve identity after a complete replay.
          // The first append must read at most the normalized suffix.
          assert.equal(stream.stats.full, before.full, source);
          assert.ok(stream.stats.lexUnits - before.lexUnits <= next.length + delta.length, source);
          kept++;
        }
      }
    } else if (changes && i === 1) {
      assert.notDeepStrictEqual(blocks[0], initial[0], source);
      assert.equal(stream.stats.full - before.full, 1, source);
      changed++;
    } else if (prose.startsWith('>') && i === 1) {
      // There is no cut below a quote, so this write reads all of it again.
      assert.equal(stream.stats.full - before.full, 1, source);
      quotes++;
    }
    previous = actual;
  }
  for (const [direct, parsed, stock] of history) {
    assert.deepStrictEqual(direct, stock);
    assert.deepStrictEqual(parsed, stock);
  }
}

for (const line of rows) {
  const row = JSON.parse(line) as Example;
  replay(row, '\n');
  replay(row, '\r\n');
}
assert.equal(rows.length, 137);
assert.equal(prefixes, 1572);
assert.deepStrictEqual(cuts, { block: 188, number: 16, table: 10, rejected: 60 });
assert.equal(projected, 1284);
assert.equal(kept, 202);
assert.equal(changed, 14);
assert.equal(quotes, 12);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} interruption prefixes. Checked ${String(projected)} ` +
    `suffix projections, ${String(kept)} retained cuts and ${String(changed)} counterexamples to broader cuts.`,
);
