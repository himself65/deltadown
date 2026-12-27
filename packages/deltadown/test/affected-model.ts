import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { isDeepStrictEqual as same } from 'node:util';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type Token, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  append: string;
  links: { key: string; href: string; title: string | null }[];
  changed: string[];
  selected: boolean[];
}
interface Example {
  start: string;
  jobs: string[];
  steps: Step[];
}

function inputs(block: Token): string[] {
  switch (block.type) {
    case 'list':
      return tokenAt([block], 0, 'list').items.flatMap((item) => item.tokens.flatMap(inputs));
    case 'blockquote':
      return tokenAt([block], 0, 'blockquote').tokens.flatMap(inputs);
    case 'table': {
      const table = tokenAt([block], 0, 'table');
      return [table.header, ...table.rows].flatMap((row) => row.map((cell) => cell.text));
    }
    case 'heading':
    case 'paragraph':
    case 'text':
      return [tokenAt([block], 0, block.type).text];
    default:
      return [];
  }
}

let prefixes = 0;
let replayed = 0;
let skipped = 0;
let sharedRows = 0;
let sharedCells = 0;

function checkSharing(previous: TokensList, next: TokensList) {
  if (same(previous[0], next[0])) assert.strictEqual(previous[0], next[0]);
  if (previous[0]?.type !== 'table') return;
  const before = tokenAt(previous, 0, 'table');
  const after = tokenAt(next, 0, 'table');
  if (same(before.rows, after.rows)) assert.strictEqual(before.rows, after.rows);
  const rows = [after.header, ...after.rows];
  for (const [i, row] of [before.header, ...before.rows].entries()) {
    const current = rows[i];
    assert.ok(current);
    if (same(row, current)) {
      assert.strictEqual(current, row);
      sharedRows++;
    }
    for (const [j, cell] of row.entries()) {
      if (same(current[j], cell)) {
        assert.strictEqual(current[j], cell);
        sharedCells++;
      }
    }
  }
}

function session(newline: string) {
  const stream = createIncrementalLexer();
  const parser = new Marked(createIncrementalLexer().extension);
  const history: [TokensList, TokensList][] = [];
  let source = '';
  function write(chunk: string) {
    const delta = chunk.replaceAll('\n', newline);
    source += delta;
    const actual = stream.write(delta);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([actual, expected]);
    prefixes++;
    return actual;
  }
  function check() {
    assert.deepStrictEqual(stream.end(), marked.lexer(source));
    for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
  }
  return { stream, write, check };
}

function replay(example: Example, newline: string) {
  const { stream, write, check } = session(newline);
  let before = write(example.start);
  assert.deepStrictEqual(Object.keys(before.links), []);
  const first = before[0];
  assert.ok(first);
  assert.deepStrictEqual(inputs(first), example.jobs);
  for (const step of example.steps) {
    const prior = stream.stats;
    const after = write(step.append);
    const stats = stream.stats;
    const label = `${example.start} + ${step.append}`;
    const links = Object.entries(after.links).map(([key, { href, title }]) => ({
      key,
      href,
      title: title ?? null,
    }));
    assert.deepStrictEqual(links, step.links, label);
    const keys = new Set([...Object.keys(before.links), ...Object.keys(after.links)]);
    const changed = [...keys].filter((key) => !same(before.links[key], after.links[key]));
    assert.deepStrictEqual(changed, step.changed, label);
    const selected = example.jobs.filter((_, i) => step.selected[i]);
    assert.equal(stats.full, prior.full, label);
    assert.equal(stats.rebindings - prior.rebindings, 1, label);
    assert.equal(stats.inlineCalls - prior.inlineCalls, selected.length, label);
    const units = selected.reduce((total, text) => total + text.length, 0);
    assert.equal(stats.inlineUnits - prior.inlineUnits, units, label);
    replayed += selected.length;
    if (changed.length)
      skipped += example.jobs.filter((text, i) => text.includes('[') && !step.selected[i]).length;
    checkSharing(before, after);
    before = after;
  }
  check();
}

const lines = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'AffectedVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');
for (const line of lines) {
  const example = JSON.parse(line) as Example;
  replay(example, '\n');
  replay(example, '\r\n');
}

// A newly recognized link can absorb an anchor close. This changes
// autolinking even in a cell with no brackets. These tables fall outside
// the independent-job assumption and must take the full recovery path.
for (const [label, visible] of [
  ['[</a>][ref]', true],
  ['[ref] www.example.org', false],
] as const) {
  const { stream, write, check } = session('\n');
  const body = `| <a href="x"> | ${label} |\n|-|-|\n| www.example.org | </a> |`;
  const before = write(`${body}\n\n[ref]`);
  const prior = stream.stats;
  const after = write(': /dest');
  const auto = (list: TokensList) =>
    tokenAt(list, 0, 'table').rows[0]?.[0]?.tokens.some((t) => t.type === 'link');
  assert.equal(auto(before), visible);
  assert.equal(auto(after), false);
  assert.equal(stream.stats.full - prior.full, 1);
  assert.equal(stream.stats.rebindings, prior.rebindings);
  check();
}
assert.equal(lines.length, 27);
assert.equal(prefixes, 544);
assert.equal(replayed, 384);
assert.equal(skipped, 336);
assert.equal(sharedRows, 108);
assert.equal(sharedCells, 314);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes. Replayed ${String(replayed)} jobs and skipped ${String(skipped)} bracketed jobs on dictionary changes. Retained ${String(sharedRows)} row and ${String(sharedCells)} cell references.`,
);
