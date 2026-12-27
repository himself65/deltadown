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

test('a provisional bold label can settle without re-reading the list or losing real spaces', () => {
  for (const spaces of ['', ' ', '  ']) {
    for (const sep of ['\n', '\n\n']) {
      const parts = [`7. first${sep}8. **Item${spaces}`, ' 2*', '*', ' ', '说明', ' text'];
      const result = replay(parts);
      assert.equal(result.stats.lexCalls, 1);
      assert.equal(
        tokenAt(result.end(), 0, 'list').items[1]?.text,
        `**Item${spaces} 2** 说明 text`,
      );
    }
  }
});

test('provisional emphasis retreats on list interruptions, tasks and inherited context', () => {
  for (const [initial, delta] of [
    ['- **La', 'bel**\n  - nested'],
    ['- **La', 'bel**\n\n- loose'],
    ['- **La', '\ttext'],
    ['- **La', '<code>more'],
    ['- **La', '\r\n# Heading'],
    ['- [x] **La', 'bel** text'],
    ['[id]: /url\n\n- **La', 'bel** [id]'],
    ['- **La', 'bel** [id]\n\n[id]: /url'],
    ['- **', '*'],
    ['- **La\n', 'new line'],
  ] as const) {
    assert.ok(replay([initial, delta]).stats.lexCalls > 1);
  }
});

test('a reopened bold label keeps the CJK underscore rule across the first cut', () => {
  for (const gap of ['', ' ', '  ']) {
    const result = replay([`- **Item${gap}`, '2** 中_“x y', '”_']);
    assert.equal(result.stats.lexCalls, 1);
  }
});
