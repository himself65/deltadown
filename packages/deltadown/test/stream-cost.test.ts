import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Lexer, Marked, type TokensList } from 'marked';
import { test, vi } from 'vitest';
import { tokenAt } from './tokens.ts';

const settings = {
  tags: { stock: {}, reference: { attributes: ['url', 'title'] } },
  cjkEmphasis: true,
  singleTilde: false,
  cjkUrlBoundary: true,
};
const full = new Marked(createMarkdownExtension(settings));

function replay(parts: string[]) {
  const stream = createIncrementalLexer(settings);
  const parser = new Marked(createIncrementalLexer(settings).extension);
  const history: [TokensList, TokensList][] = [];
  let src = '';
  for (const part of parts) {
    src += part;
    const before = full.lexer(src);
    const actual = stream.write(part);
    assert.deepStrictEqual(actual, before, src);
    assert.equal(parser.parse(src), full.parse(src), src);
    history.push([actual, before]);
  }
  for (const [snapshot, expected] of history) assert.deepStrictEqual(snapshot, expected);
  return stream;
}

test('adjacent literal and pending tags in plain prose skip the masked inline parse', () => {
  const src = '看<stock>A</stock><reference url="test">**x** & y</reference>。<sto';
  const expected = full.lexer(src);
  const stream = createIncrementalLexer(settings);
  const inline = vi.spyOn(Lexer.prototype, 'inlineTokens');
  try {
    assert.deepStrictEqual(stream.write(src), expected);
    assert.equal(inline.mock.calls.length, 0);
  } finally {
    inline.mockRestore();
  }
});

test('mixed Markdown or inherited HTML state still goes through the surrounding grammar', () => {
  for (const prefix of [
    '**bold ',
    '[title ',
    'x@example.com ',
    'www.example.com ',
    'a &amp; ',
    '\\',
    '`code ',
    '<code>\n\n',
    '<a href="x">\n\n',
    'first  \n',
    'first <span title="',
    'miq0 <unknown> ',
    '- [x] ',
    '| value |\n|---|\n| ',
  ]) {
    replay([prefix, '<sto', 'ck>**a**</stock>', ' word', '](url) ** ` |']);
  }
  replay(['看<st', 'ock>A</stock><reference url="', 'x">a', '</ref', 'erence>', ' **b**']);
});
