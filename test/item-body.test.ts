import assert from 'node:assert/strict';
import { Marked, marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { test } from 'vitest';
import { tokenAt } from './tokens.ts';

test('a step with open code can append across whitespace without another block pass', () => {
  const stream = createIncrementalLexer();
  let source = '1. Before\n\n2. Run this:\n\n   ```js\n   x';
  const initial = stream.write(source);
  const saved = marked.lexer(source);
  const stats = stream.stats;
  for (const chunk of [
    ' ',
    ' ',
    '\r',
    '\n ',
    '  ',
    'const a = x[i] < 5;',
    '\n\n',
    '     ',
    '\n   next',
    '\n   `',
    '`',
  ]) {
    source += chunk;
    const tokens = stream.write(chunk);
    assert.deepStrictEqual(tokens, marked.lexer(source), source);
    const list = tokenAt(tokens, 0, 'list');
    const first = tokenAt(initial, 0, 'list');
    assert.strictEqual(list.items[0], first.items[0]);
    assert.strictEqual(list.items[1]?.tokens[0], first.items[1]?.tokens[0]);
    assert.equal(stream.stats.lexCalls, stats.lexCalls);
  }
  for (const chunk of ['`', '\n\n   Output', '\n3. After', '\n\n[x]: /u']) {
    source += chunk;
    assert.deepStrictEqual(stream.write(chunk), marked.lexer(source));
  }
  assert.deepStrictEqual(initial, saved);
});

test('loose list paragraphs re-read the final paragraph only', () => {
  const stream = createIncrementalLexer();
  let source = '- First\n\n  Second';
  const first = tokenAt(stream.write(source), 0, 'list').items[0]?.tokens[0];
  assert.ok(first);
  for (let i = 0; i < 100; i++) {
    for (const chunk of ['\n', '\n ', ' ', `More **${i}**`, ' text']) {
      const before = stream.stats;
      source += chunk;
      const tokens = stream.write(chunk);
      assert.deepStrictEqual(tokens, marked.lexer(source));
      assert.strictEqual(tokenAt(tokens, 0, 'list').items[0]?.tokens[0], first);
      assert.ok(stream.stats.lexUnits - before.lexUnits <= 32);
    }
  }
});

test('reconsider list indentation, queue state, and paragraph classification on exit', () => {
  for (const next of [
    '\n lazy',
    '\n  ~~~',
    '\n  ---',
    '\n  |--|--|',
    '\n\tcontinued',
    '\n\n- [x] task',
    '\n  <a x>',
    '\n  [q]',
    '\n  > quote',
    '\n  # title',
    '\n  - nested',
  ]) {
    const stream = createIncrementalLexer();
    const parser = new Marked(stream.extension);
    let source = '';
    for (const chunk of ['- Start\n\n  Next', ' text', next, '\n  www.a.com', '\n\n[q]: /link']) {
      source += chunk;
      assert.equal(parser.parse(source), marked.parse(source), source);
      assert.deepStrictEqual(stream.end(), marked.lexer(source), source);
    }
  }
});
