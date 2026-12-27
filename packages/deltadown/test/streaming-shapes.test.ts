import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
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

function units(source: string, size: number): number {
  const stream = createIncrementalLexer();
  let tokens = marked.lexer('');
  for (let at = 0; at < source.length; at += size)
    tokens = stream.write(source.slice(at, at + size));
  assert.deepStrictEqual(tokens, marked.lexer(source));
  return stream.stats.lexUnits + stream.stats.inlineUnits;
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

test('text settles at word starts and next to full-width punctuation', () => {
  for (const source of [
    '）**”* b', // not the same as the start of the input
    '。**，* b',
    'a *~ b* c',
    'a_b c_ d_',
    '._a_.y@x.io',
    'a-_a_+y@x.io',
    'x.__xy__.name@example.com',
    '中_文 x_',
    'a  \n𠀀_b c_',
    'a𠀀_b c_ d', // Marked reads one UTF-16 unit before an underscore
    '[𠀀_b] c_ d 𝟙__e__ 𝐀_f_g',
    'a &b c &#65; d', // a numeric reference escapes the earlier "&"
    '&，;&#5;',
    '[a] hy z\n', // the text keeps the shape of an unresolved reference
    '说明**重点**，再看`码`😀和~~删~~。[链](u)吗',
    'a@b.c d www.e.f g http://h.i，j',
    '[1] A, *B*. <b>c</b> 2 * 3 < 4 \\d',
  ])
    check(source);
});

test('a line can stop inside its indentation, delimiter run or hard break', () => {
  for (const source of [
    'a b\n \nc',
    'a b\n  *\nc*',
    '**a**  \n b\nc',
    '**a**  \n \nb',
    'a  \n i\nj',
    'a **b**\\\n  **c**: d\n``e``\n',
    '{\n  "a": 1,\n  "b_c": [2]\n}\n',
    '"a\nb\n\nc" d',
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

test('common answer shapes read each unit a constant number of times', () => {
  for (const part of [
    'Here is **the** plan:\n- one *item* of text\n- another `item`\n\n',
    '说明**重点**，再看`代码`和更多的中文内容，没有空格。',
    '**Name:** some text here\n',
    '  "key": "value with text",\n',
    'Some words, then `code` and **bold** text (and more). ',
    'Run this:\n```sh\nls -la\n```\nThen read the text below.\n',
    '- A bullet with **bold:** text\n- Another one\n\n10. Step\n   - nested text\n',
  ]) {
    const short = units(part.repeat(Math.ceil(1024 / part.length)), 16) / 1024;
    const long = units(part.repeat(Math.ceil(4096 / part.length)), 16) / 4096;
    assert.ok(
      long < Math.max(6, short * 1.5),
      `${JSON.stringify(part)}: ${String(short)} then ${String(long)}`,
    );
  }
});
