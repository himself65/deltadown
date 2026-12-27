import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked, type Token, type Tokens, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface ListCase {
  kind: 'list';
  before: string;
  pendingTitle: boolean;
  detect: boolean;
  raw: string;
  blocks: { raw: number[]; indented: boolean }[];
  markers: number[];
  claimed: number[];
  accept: boolean;
}
interface TailContext {
  prior: string;
  detect: boolean;
}
interface TailCase {
  kind: 'tail';
  left: string;
  right: string;
  first: boolean;
  contexts: TailContext[];
  accept: boolean;
}

interface SiblingCase {
  kind: 'sibling';
  kept: string;
  left: string;
  right: string;
  inherited: boolean;
  old: string[];
  fresh: string[];
  outer: boolean;
  probe: boolean;
  accept: boolean;
}
type Example = ListCase | TailCase | SiblingCase;

function nestedCode(token: Token): Tokens.Code[] {
  if (token.type === 'code') return [tokenAt([token], 0, 'code')];
  if (token.type !== 'list') return [];
  return tokenAt([token], 0, 'list').items.flatMap((item) => item.tokens.flatMap(nestedCode));
}

function checkOrigins(row: ListCase, tokens: TokensList) {
  const list = tokenAt(tokens, -3, 'list');
  assert.equal(list.raw, row.raw);
  const blocks = nestedCode(list).map((code) => ({
    raw: code.raw,
    indented: code.codeBlockStyle === 'indented',
  }));
  assert.deepStrictEqual(
    blocks,
    row.blocks.map(({ raw, indented }) => ({ raw: String.fromCharCode(...raw), indented })),
  );
  const markers = Array.from(list.raw.matchAll(/\]:/g), (m) => m.index);
  assert.deepStrictEqual(markers, row.markers);
  assert.equal(new Set(row.claimed).size, row.claimed.length);
  for (const i of row.claimed) assert.ok(markers.includes(i));
  if (row.accept) assert.deepStrictEqual(row.claimed, markers);
}

let prefixes = 0;
let resumed = 0;
let skippedLists = 0;
let skippedTails = 0;
let rebound = 0;
let localOnly = 0;
let joined = 0;

function replay(row: ListCase | SiblingCase | (TailCase & TailContext), newline: string) {
  const lexer = createIncrementalLexer();
  const snapshots: [TokensList, TokensList][] = [];
  let source = '';
  function write(chunk: string) {
    const delta = chunk.replaceAll('\n', newline);
    source += delta;
    const actual = lexer.write(delta);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    snapshots.push([actual, expected]);
    prefixes++;
    return actual;
  }

  if (row.kind === 'list') {
    const initial = write(`${row.before}${row.raw}\n\nNext`);
    checkOrigins(row, initial);
    const stats = lexer.stats;
    const after = write('"');
    assert.equal(stats.fallback, Number(row.detect), source);
    const keep = (!row.detect || row.accept) && !row.pendingTitle;
    assert.equal(lexer.stats.full - stats.full, Number(!keep), source);
    assert.equal(lexer.stats.fallback - stats.fallback, Number(!keep), source);
    if (keep) {
      assert.strictEqual(initial.at(-3), after.at(-3));
      if (row.detect) resumed++;
      else skippedLists++;
    } else if (row.before) {
      // Neither a label nor a title crosses the blank line before the list.
      assert.equal(after.length, initial.length);
      assert.equal(after.links.x?.title, undefined);
    }
    write('\n\n[x]: /late\n\nAfter [x]');
  } else if (row.kind === 'sibling') {
    const intro = row.inherited ? '[old]: /value\n\n' : 'Before [ref]\n\n';
    // Establish an outer checkpoint even if a marker arrives in the kept items.
    write(intro + row.kept.slice(0, 1));
    const initial = write(row.kept.slice(1) + row.left);
    const index = initial.findIndex((block) => block.type === 'list');
    const kept = tokenAt(initial, index, 'list').items.slice(0, -1);
    assert.equal(kept.map((item) => item.raw).join(''), row.kept);
    assert.deepStrictEqual(Object.keys(initial.links), row.old);
    const suffix = row.left + row.right;
    assert.deepStrictEqual(Object.keys(marked.lexer(suffix).links), row.fresh);
    const stats = lexer.stats;
    const after = write(row.right);
    const items = tokenAt(after, index, 'list').items;
    for (const [i, item] of kept.entries()) assert.equal(items[i] === item, row.accept, source);
    if (row.accept) {
      joined++;
      assert.deepStrictEqual(after.links, initial.links);
    }
    if (row.fresh.includes('ref')) {
      assert.equal(after.links.ref?.href, '/dest');
      assert.notStrictEqual(after[0], initial[0]);
    }
    const probe = row.probe ? suffix.length : 0;
    // After a rejected sibling probe, reserve the second block call
    // for full recovery instead of trying another speculative cut.
    const outer = row.outer && (!row.probe || row.accept);
    const fullTail = row.accept ? 0 : row.kept.length + suffix.length;
    assert.equal(
      lexer.stats.lexUnits - stats.lexUnits,
      probe + fullTail + (outer ? 0 : intro.length),
      source,
    );
    assert.equal(lexer.stats.full - stats.full, Number(!outer), source);
    assert.equal(lexer.stats.fallback - stats.fallback, 1, source);
    assert.equal(lexer.stats.rebindings - stats.rebindings, Number(outer), source);
  } else {
    const initial = write(row.prior + row.left);
    const stats = lexer.stats;
    const after = write(row.right);
    assert.equal(lexer.stats.fallback - stats.fallback, Number(row.detect), source);
    assert.equal(lexer.stats.full - stats.full, Number(row.detect && !row.accept), source);
    assert.equal(
      lexer.stats.rebindings - stats.rebindings,
      Number(row.detect && row.accept),
      source,
    );
    if (!row.detect) skippedTails++;
    if (row.detect && row.accept) {
      rebound++;
      if (!row.first) localOnly++;
      if (!after.links.x) assert.strictEqual(initial[0], after[0]);
    }
    write(' more');
  }
  assert.deepStrictEqual(lexer.end(), marked.lexer(source));
  for (const [actual, expected] of snapshots) assert.deepStrictEqual(actual, expected);
}

const lines = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'MarkerVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');
for (const line of lines) {
  const row = JSON.parse(line) as Example;
  for (const nl of ['\n', '\r\n']) {
    if (row.kind !== 'tail') replay(row, nl);
    else for (const context of row.contexts) replay({ ...row, ...context }, nl);
  }
}
assert.equal(lines.length, 92);
assert.equal(prefixes, 660);
assert.equal(joined, 18);
assert.equal(skippedLists, 28);
assert.equal(skippedTails, 26);
assert.equal(resumed, 36);
assert.equal(rebound, 24);
assert.equal(localOnly, 16);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} marker prefixes, ${String(skippedLists)} lists and ${String(skippedTails)} tails filtered before recovery, ${String(joined)} sibling joins, ${String(resumed)} resumptions and ${String(rebound)} tail rebindings (${String(localOnly)} via local witnesses alone).`,
);
