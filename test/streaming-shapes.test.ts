import assert from 'node:assert/strict';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { test } from 'vitest';

// Every two-part split and every single-unit write, with an earlier snapshot kept.
function check(source: string): void {
  const units = createIncrementalLexer();
  let read = '';
  for (const unit of source) {
    read += unit;
    assert.deepStrictEqual(units.write(unit), marked.lexer(read), JSON.stringify(read));
  }
  for (let at = 1; at < source.length; at++) {
    const stream = createIncrementalLexer();
    const first = stream.write(source.slice(0, at));
    assert.deepStrictEqual(stream.write(source.slice(at)), marked.lexer(source));
    assert.deepStrictEqual(first, marked.lexer(source.slice(0, at)));
  }
}

test('a block that ends its neighbour needs no blank line', () => {
  for (const source of [
    'a\n0. d\n-i', // only "1." can interrupt a paragraph
    'a | b\n- | -\nc', // a bullet and a pipe can become a delimiter row
    'a\n- - -\nb',
    'a\n-\tb\n===\n', // the Setext rule runs over a bullet and a tab
    '10. a\n   - b\n11. c\n   - d\n',
    '[a]\n- b\n[c]: /d\n',
    '[a]:\n- "t"\n',
    'a\n**b**\n- **c** d\n# e\n```\nf\n```\ng\n===\n',
    'a\n<div>\n- b\n\nc <a>\n- http://d.e\n',
  ])
    check(source);
});

test('a type 7 HTML line stays open until a blank line', () => {
  for (const source of [
    '<think>\na\n**b**\n</think>\nc\n\nd',
    '<think\n>a',
    'a\n<b-c>\nd\n\ne',
    '<x-y>\n\n- a',
  ])
    check(source);
});

test('a target followed by a plain word is never a definition', () => {
  for (const source of [
    '[a]: b c\n\n[a] d',
    '[a]: b "c\n\n[a]"',
    '[a]: b\nc d\n[a]',
    '[a]: <b c> d\n[a]',
    '[a]:\n b c\n',
    '[a]\n\n> [a]:\n> b\n', // the next line can start with a container marker
    '[a]\n\n> - [a]:\n>   b c\n',
  ])
    check(source);
});
