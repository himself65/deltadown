import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, marked } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  kind: 'list' | 'heading' | 'hr' | 'other';
  raw: string;
  tail: string;
  cut: boolean;
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'BlockCutVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);

function replay({ kind, raw, tail, cut }: Example, newline: string) {
  const stream = createIncrementalLexer();
  const first = (raw + tail).replaceAll('\n', newline);
  const prior = stream.write(first);
  const expected = marked.lexer(first);
  assert.deepStrictEqual(prior, expected, first);
  if (kind === 'list' && cut) {
    // Challenge the negative result with complete bullets and extensions
    // of unfinished decimal runs, including a new line after the marker.
    for (const extra of ['', ' ', '. item', ')\titem', '0. item', '\n- more']) {
      assert.equal(Lexer.rules.block.gfm.list.test(tail + extra), false, tail);
    }
  } else if (kind === 'heading' || kind === 'hr') {
    assert.equal(tokenAt(prior, 0, kind).raw, raw);
  }

  // The second write has a single LF before a new block. These fixtures
  // force a block pass, making its measured input reveal the selected cut.
  const stats = stream.stats;
  const delta = ' now\n# Next';
  const chunk = delta.replaceAll('\n', newline);
  const current = stream.write(chunk);
  assert.deepStrictEqual(current, marked.lexer(first + chunk), first);
  assert.deepStrictEqual(prior, expected, first);
  // The first write cannot seal a list at its own bare bullet. The
  // second write confirms a sibling instead (Siblings.bare_correct).
  // That retains the first item, whereas a block cut retains the list.
  const sibling = kind === 'list' && !cut && tail.replace(/ +$/, '') === raw[0];
  const length = (cut || sibling ? 0 : raw.length) + tail.length + delta.length;
  assert.equal(stream.stats.lexUnits - stats.lexUnits, length, first);
  assert.equal(stream.stats.full - stats.full, Number(!cut && !sibling), first);
  if (cut) assert.strictEqual(current[0], prior[0], first);
  if (sibling) {
    const old = tokenAt(prior, 0, 'list');
    const next = tokenAt(current, 0, 'list');
    assert.equal(old.items.at(-1)?.raw, raw[0]);
    assert.notStrictEqual(next, old);
    assert.strictEqual(next.items[0], old.items[0]);
  }
}

const rows = vectors.trim().split('\n');
let gaps = 0;
let lines = 0;
for (const row of rows) {
  const example = JSON.parse(row) as Example;
  replay(example, '\n');
  replay(example, '\r\n');
  if (example.cut && example.kind === 'list') gaps++;
  if (example.cut && example.kind !== 'list') lines++;
}
assert.deepStrictEqual([rows.length, gaps, lines], [165, 58, 34]);
console.log(
  `Lean / bundled JS / Marked agree on ${String(4 * rows.length)} prefixes of ${String(2 * rows.length)} streams, including ${String(2 * gaps)} list cuts and ${String(2 * lines)} single-line cuts.`,
);

// Independent contexts are premises of the model. Exercise changes
// which can reopen a list, alter old inline content or affect later URLs.
for (const parts of [
  ['1. A\n\n12345678', '9', '.', ' item'],
  ['- A\n\n- - -', ' more', '\n- after'],
  ['# Heading\r', '\n', '\r', '\nNext'],
  ['# [ref]\nNext', '\n\n[ref]', ': /late'],
  ['# See <a href="/url">\nwww.', 'example.org', '</a>'],
  ['[label\n\n---\ntext', ']', ': /late'],
]) {
  const stream = createIncrementalLexer();
  let source = '';
  const history = parts.map((part) => {
    source += part;
    const actual = stream.write(part);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    return { actual, expected };
  });
  for (const { actual, expected } of history) assert.deepStrictEqual(actual, expected, source);
}
