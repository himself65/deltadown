// Before Marked 18.4.5 adds a line to an item that ends in markers alone, it reads the item ahead.
// Long items share an allowance for this, so they can depend on lists far above them.
import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
import { test } from 'vitest';
import type { Engine } from '../src/engine.js';
import { createFastStream } from '../src/fast.js';
import { createSmallStream } from '../src/small.js';

const nested = (depth: number) => `${'- '.repeat(depth)}1.\nlazy\n`;
const spent = `Intro\n\n${nested(220)}\nText\n\n`;
const next = `- x\n  ${nested(40)}`;

test('a short item with a lazy line stays on the fast paths', () => {
  const stream = createIncrementalLexer();
  let source = '';
  for (const chunk of ['Text\n\n', '- - 1.\n', 'lazy', '\n\nMore\n\n', 'text']) {
    source += chunk;
    assert.deepStrictEqual(stream.write(chunk), marked.lexer(source), source);
  }
  const { full, lexUnits } = stream.stats;
  assert.deepStrictEqual(stream.write(' **b**'), marked.lexer(`${source} **b**`));
  assert.equal(stream.stats.full, full);
  assert.ok(stream.stats.lexUnits - lexUnits <= 'text **b**'.length);
});

test('an item can depend on a list far above it', () => {
  const types = (source: string) => marked.lexer(source).map(({ type }) => type);
  assert.deepStrictEqual(types(next), ['list', 'paragraph']);
  assert.deepStrictEqual(types(spent + next).slice(-1), ['list']);
});

test('an item that needs the shared allowance is read with the complete text', () => {
  const stream = createIncrementalLexer();
  const history: [unknown, unknown][] = [];
  let source = '';
  for (const chunk of [
    spent.slice(0, 300),
    spent.slice(300),
    next.slice(0, 50),
    next.slice(50),
    '\nEnd',
    ' **b**',
  ]) {
    source += chunk;
    history.push([stream.write(chunk), marked.lexer(source)]);
    assert.deepStrictEqual(stream.end(), history.at(-1)?.[1]);
  }
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
  // Equal blocks keep their identity, and another text returns to the fast paths.
  const [first] = stream.end();
  assert.strictEqual(stream.write('!')[0], first);
  assert.deepStrictEqual(stream.update('One'), marked.lexer('One'));
  const { full } = stream.stats;
  assert.deepStrictEqual(stream.write(' two'), marked.lexer('One two'));
  assert.equal(stream.stats.full, full);
});

test('the engines can change while such an item is there', () => {
  const chunks = [
    spent.slice(0, 442),
    spent.slice(442),
    next.slice(0, 50),
    next.slice(50),
    '\nEnd',
    ' **b**',
  ];
  for (let count = 0; count <= chunks.length; count++) {
    const small = createSmallStream();
    let engine: Engine = small;
    let source = '';
    for (const [i, chunk] of chunks.entries()) {
      if (i === count) engine = createFastStream(undefined, small.state());
      source += chunk;
      assert.deepStrictEqual(engine.write(chunk), marked.lexer(source), String(count));
    }
  }
});
