import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { isDeepStrictEqual as same } from 'node:util';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  stable: string[];
  extra: string[];
  rest: string;
  more: string[];
  adopt: boolean;
  saved: number;
  live: number;
  independent: boolean;
}

let prefixes = 0;
let adopted = 0;
let suffixOnly = 0;
let sharedRows = 0;
let replayed = 0;
let inheritedCuts = 0;
let retainedTables = 0;

function check(example: Example, newline: string) {
  const stream = createIncrementalLexer();
  const html = new Marked(createIncrementalLexer().extension);
  const history: [TokensList, TokensList][] = [];
  let source = '';
  function write(chunk: string) {
    source += chunk;
    const actual = stream.write(chunk.replaceAll('\n', newline));
    const wire = source.replaceAll('\n', newline);
    const expected = marked.lexer(wire);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(html.parse(wire), marked.parse(wire), source);
    history.push([actual, expected]);
    prefixes++;
    return actual;
  }

  const { stable, extra, rest, adopt, saved, independent } = example;
  const local = extra.join('') + rest;
  // Seed with only the established prefix. The suffix can already
  // resolve a provisional link that must disappear on a later write.
  const seed = stable.length ? write(stable.join('') + local.slice(0, 1)) : stream.end();
  let before = write(stable.length ? local.slice(1) : local);
  const raws = [...stable, ...extra];
  assert.deepStrictEqual(
    before.slice(0, raws.length).map((t) => t.raw),
    raws,
  );
  assert.equal(
    before
      .slice(saved)
      .map((t) => t.raw)
      .join('').length,
    example.live,
  );
  if (adopt) {
    adopted++;
    const prefix = marked.lexer(raws.join('').replaceAll('\n', newline));
    assert.deepStrictEqual(prefix.links, seed.links);
    if (Object.keys(seed.links).length) inheritedCuts++;
  }

  let live = example.live;
  for (const chunk of example.more) {
    const prior = stream.stats;
    const next = write(chunk);
    const stats = stream.stats;
    live += chunk.length;
    // The measured block input distinguishes a moved cut from merely
    // retaining the old one. Existing definitions must still win.
    const rebound = saved > 0 && independent;
    assert.equal(stats.fallback - prior.fallback, 1, source);
    assert.equal(stats.rebindings - prior.rebindings, Number(rebound), source);
    assert.equal(stats.full - prior.full, Number(!rebound), source);
    assert.equal(stats.lexCalls - prior.lexCalls, independent ? 1 : 2, source);
    assert.equal(stats.lexUnits - prior.lexUnits, live + (independent ? 0 : source.length), source);
    if (!rebound) replayed++;
    if (adopt && rebound) {
      suffixOnly++;
      for (const key of Object.keys(seed.links)) {
        assert.strictEqual(before.links[key], seed.links[key]);
        assert.strictEqual(next.links[key], seed.links[key]);
      }
      assert.strictEqual(before[saved - 1], next[saved - 1]);
      if (before[stable.length]?.type === 'table') {
        const old = tokenAt(before, stable.length, 'table');
        const fresh = tokenAt(next, stable.length, 'table');
        assert.ok(old.rows[1]);
        assert.strictEqual(old.rows[1], fresh.rows[1]);
        assert.strictEqual(old.rows[0]?.[1], fresh.rows[0]?.[1]);
        assert.strictEqual(old.header[0], fresh.header[0]);
        if (same(before.links.ref, next.links.ref)) {
          assert.strictEqual(old, fresh);
          retainedTables++;
        } else {
          assert.notStrictEqual(old.header[1], fresh.header[1]);
          assert.notStrictEqual(old.rows[0]?.[0], fresh.rows[0]?.[0]);
        }
        sharedRows++;
      }
    }
    if (chunk === '"') {
      assert.equal(next.length, before.length);
      assert.equal(next[0]?.type, 'paragraph');
    }
    before = next;
  }
  assert.deepStrictEqual(stream.end(), marked.lexer(source.replaceAll('\n', newline)));
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
}

const lines = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'AdoptVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');
for (const line of lines) {
  const example = JSON.parse(line) as Example;
  check(example, '\n');
  check(example, '\r\n');
}
assert.equal(lines.length, 21);
assert.equal(prefixes, 186);
assert.equal(adopted, 32);
assert.equal(suffixOnly, 110);
assert.equal(sharedRows, 54);
assert.equal(replayed, 24);
assert.equal(inheritedCuts, 8);
assert.equal(retainedTables, 14);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes. Adopted ${String(adopted)} cuts, ` +
    `${String(inheritedCuts)} with inherited links. Checked ${String(suffixOnly)} suffix passes, ` +
    `${String(sharedRows)} retained rows, ${String(retainedTables)} retained tables and ${String(replayed)} full replays.`,
);
