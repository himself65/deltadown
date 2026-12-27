import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Binding {
  tag: string;
  href: string;
  title: string | null;
}
interface Example {
  prior: string;
  start: string;
  raws: string[];
  defs: Binding[];
  initial: Binding[];
  count: number;
  live: string;
  steps: { append: string; links: Binding[] }[];
}

/** Marked's types leave out that a definition may have no title. */
function titleOf({ title }: { title?: string | null }) {
  return title ?? null;
}

function bindings(tokens: TokensList): Binding[] {
  return Object.entries(tokens.links).map(([tag, link]) => ({
    tag,
    href: link.href,
    title: titleOf(link),
  }));
}

let prefixes = 0;
let saved = 0;
let replays = 0;
let suffixes = 0;
let shared = 0;

function check(example: Example, newline: string) {
  const stream = createIncrementalLexer();
  const parser = new Marked(createIncrementalLexer().extension);
  const history: [TokensList, TokensList][] = [];
  let source = '';
  function write(chunk: string) {
    const wire = chunk.replaceAll('\n', newline);
    source += wire;
    const actual = stream.write(wire);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([actual, expected]);
    prefixes++;
    return actual;
  }

  // Roll the first [ into a setup write to save a paragraph or a
  // previous run. Its winning dictionary belongs to the older prefix.
  const { prior, start, count } = example;
  let base = 0;
  if (prior) {
    assert.equal(start[0], '[');
    const setup = write(`${prior}[`);
    assert.equal(setup.at(-1)?.raw, '[');
    base = setup.length - 1;
  }
  const first = write(start.slice(prior ? 1 : 0));
  assert.deepStrictEqual(bindings(first), example.initial, source);
  const defs = example.raws.map((raw, i) => {
    const token = tokenAt(first, base + i, 'def');
    assert.equal(token.raw, raw, source);
    const { tag, href } = token;
    return { tag, href, title: titleOf(token) };
  });
  assert.deepStrictEqual(defs, example.defs, source);
  assert.equal(example.raws.slice(0, count).join('') + example.live, start);
  saved += count;

  let units = example.live.length;
  for (const { append, links } of example.steps) {
    const before = stream.stats;
    const next = write(append);
    const stats = stream.stats;
    units += append.length;
    assert.deepStrictEqual(bindings(next), links, source);
    assert.equal(stats.fallback - before.fallback, 1, source);
    assert.equal(stats.lexCalls - before.lexCalls, 1, source);
    assert.equal(stats.lexUnits - before.lexUnits, units, source);
    const full = base + count === 0;
    assert.equal(stats.full - before.full, Number(full), source);
    assert.equal(stats.rebindings - before.rebindings, Number(!full), source);
    if (full) replays++;
    else suffixes++;
    for (let i = base; i < base + count; i++) {
      assert.strictEqual(next[i], first[i], source);
      shared++;
    }
  }
  assert.deepStrictEqual(stream.end(), marked.lexer(source));
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
}

const lines = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'DefinitionRunVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');
for (const line of lines) {
  const example = JSON.parse(line) as Example;
  check(example, '\n');
  check(example, '\r\n');
}
assert.equal(lines.length, 48);
assert.equal(prefixes, 466);
assert.equal(saved, 158);
assert.equal(replays, 14);
assert.equal(suffixes, 308);
assert.equal(shared, 606);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes. Saved ${String(saved)} definitions, checked ${String(suffixes)} suffix passes and ${String(replays)} full replays, retained ${String(shared)} definition references.`,
);
