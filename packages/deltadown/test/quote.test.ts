import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked } from 'marked';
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
    for (const chunk of ['\r', '\n>', ' ', `- **Step** ${String(i)}`]) {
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

// Marked looks for the end of a quote in all lines below it, but these do not change the quote.
// Text above such a block is closed too: no underline further down can make a heading of it.
test('a table or a list grows alone below a quote and other blocks that close text', () => {
  const rows = '| b | c |\n|---|---|\n' + '| d | e |\n'.repeat(20);
  const list = '- a\n' + '2) b\n'.repeat(40);
  const quotes = ['> ```\n', '> # Title\n', '> - ---\n'];
  const closers = [
    ...['> q\n>\n', '> # q\n', ' \n', '\t\n', '***\n  ', '<!-- c -->\n', '<?c?>\n', '<!C>\n'],
    ...['<![CDATA[c]]>\n', '<pre>\nc\n</pre>\n', '<style>c</style>\n', '<div>\nc\n \n'],
  ];
  for (const above of [...quotes, ...closers.map((closer) => `Intro\n${closer}`)])
    for (const text of [`a\n${rows}`, `a\n \n${rows}`, list, '2. b\n3) c\n===\n']) {
      const stream = createIncrementalLexer();
      const source = above + text;
      for (let i = 1; i <= source.length; i++)
        assert.deepStrictEqual(
          stream.write(source.slice(i - 1, i)),
          marked.lexer(source.slice(0, i)),
        );
      assert.ok(stream.stats.lexUnits < rows.length * 10, source);
    }
});

test('a list grows alone below an item that closes the text above', () => {
  for (const first of ['- |x\n', '01. |x\n', '- |\n\n  x\n']) {
    const stream = createIncrementalLexer();
    const source = `Intro\n${first}${'2) b\n'.repeat(60)}`;
    for (let i = 1; i <= source.length; i++)
      assert.deepStrictEqual(
        stream.write(source.slice(i - 1, i)),
        marked.lexer(source.slice(0, i)),
      );
    assert.ok(stream.stats.lexUnits < source.length * 10, source);
  }
});
