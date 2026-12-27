import assert from 'node:assert/strict';
import { Marked, marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { test } from 'vitest';
import { tokenAt } from './tokens.ts';

test('a quoted list grows without re-reading earlier quoted paragraphs or list items', () => {
  const stream = createIncrementalLexer();
  let source = '> Notes\n>\n> - **First** item';
  stream.write(source);
  const before = stream.write('\n> - Second');
  source += '\n> - Second';
  const original = marked.lexer(source);
  const first = tokenAt(before, 0, 'blockquote');
  const initial = stream.stats;
  for (let i = 0; i < 60; i++) {
    for (const chunk of ['\r', '\n>', ' ', `- **Step** ${i}`]) {
      source += chunk;
      const tokens = stream.write(chunk);
      assert.deepStrictEqual(tokens, marked.lexer(source));
      const quote = tokenAt(tokens, 0, 'blockquote');
      assert.strictEqual(quote.tokens[0], first.tokens[0]);
      assert.strictEqual(
        tokenAt(quote.tokens, 2, 'list').items[0],
        tokenAt(first.tokens, 2, 'list').items[0],
      );
    }
  }
  assert.deepStrictEqual(before, original);
  assert.equal(stream.stats.full, initial.full);
  assert.ok(stream.stats.lexUnits - initial.lexUnits < source.length * 5);
});

test('ambiguous lines return the full quote to Marked with its previous context', () => {
  for (const exit of [
    '\ncontinued',
    '\n>\ttext',
    '\n> > nested',
    '\n> [a]',
    '\n> <a href="u">',
    '\n\n> separate',
    '\u2028> text',
  ]) {
    const stream = createIncrementalLexer();
    const parser = new Marked(stream.extension);
    let source = '';
    for (const chunk of [
      '# Start\n> one',
      '\n>',
      ' ',
      'two',
      exit,
      '\n\n[a]: /u',
      '\n\nwww.a.org',
    ]) {
      source += chunk;
      assert.equal(parser.parse(source), marked.parse(source), source);
      assert.deepStrictEqual(stream.end(), marked.lexer(source), source);
    }
  }
});
