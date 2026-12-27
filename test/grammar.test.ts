import assert from 'node:assert/strict';
import { Marked, marked, type TokensList } from 'marked';
import {
  createIncrementalLexer,
  createMarkdownExtension,
  type MarkdownOptions,
} from 'marked-incremental';
import { test } from 'vitest';
import { tokenAt } from './tokens.ts';

function replay(options: MarkdownOptions, chunks: string[]) {
  const reader = new Marked(createMarkdownExtension(options));
  const writer = createIncrementalLexer(options);
  const updater = createIncrementalLexer(options);
  const rendering = createIncrementalLexer(options);
  const parser = new Marked(rendering.extension);
  const history: [TokensList, TokensList][] = [];
  let source = '';
  for (const chunk of chunks) {
    source += chunk;
    const expected = reader.lexer(source);
    for (const tokens of [writer.write(chunk), updater.update(source)]) {
      assert.deepStrictEqual(tokens, expected, source);
      history.push([tokens, expected]);
    }
    assert.equal(parser.parse(source), reader.parse(source), source);
    assert.deepStrictEqual(rendering.end(), expected, source);
  }
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected, source);
  return writer.end();
}

test('the three switches change independent parts of the grammar', () => {
  const reader = (options: MarkdownOptions) => new Marked(createMarkdownExtension(options));
  const text = '中**提示：**后';
  assert.equal(reader({ cjkEmphasis: true }).parseInline(text), '中<strong>提示：</strong>后');
  assert.equal(reader({ singleTilde: false }).parseInline('~x~ ~~y~~'), '~x~ <del>y</del>');
  const urls = reader({ cjkUrlBoundary: true });
  for (const mark of '。．，、？！：；（）【】「」『』〈〉《》“”‘’［］～…—') {
    const href = 'https://example.org/甲';
    const source = `${href}${mark}乙`;
    const spans = tokenAt(urls.lexer(source), 0, 'paragraph').tokens;
    assert.equal(tokenAt(spans, 0, 'link').href, href);
  }
  for (const explicit of ['<https://example.org/a，b>', '[x](https://example.org/a，b)']) {
    assert.deepStrictEqual(urls.lexer(explicit), marked.lexer(explicit));
  }
  for (const sample of [text, '~x~', 'https://example.org/a，b']) {
    assert.deepStrictEqual(createIncrementalLexer().write(sample), marked.lexer(sample));
  }
});

test('a CJK delimiter can look behind the stock word boundary', () => {
  for (const chunks of [
    ['x_：a', '_'],
    ['x__：a', '__'],
    ['[x_：] x', '_'],
    ['x_： **a** b', '_'],
    ['，\uFE0E*:', '*'],
    ['x，\uFE00**:', '**'],
    ['x。\uFE0E~~:', '~~'],
    ['- x_：a', '_'],
    ['> 中**提示：**', '再继续'],
    ['𠀀', '\uFE0E*:', '*'],
  ])
    replay({ cjkEmphasis: true, singleTilde: false, cjkUrlBoundary: true }, chunks);
});

test('each combination shares the one-shot grammar across nested blocks and table cells', () => {
  for (const cjkEmphasis of [false, true]) {
    for (const singleTilde of [false, true]) {
      for (const cjkUrlBoundary of [false, true]) {
        const options = {
          cjkEmphasis,
          singleTilde,
          cjkUrlBoundary,
          tags: { stock: {}, reference: { attributes: ['url'] } },
        };
        for (const sample of [
          '中**提示：**后 5~6，7~8，~~旧~~。https://example.org/a，继续',
          '> x_：a_\n> 甲**例：**乙\n\n- ~x~ **提示：**后\n- https://example.org/a，文',
          '|甲|乙|\n|-|-|\n|~x~|https://x.test/a，文|\n|**是：**中|<stock>EXM</stock>|',
          '见 <reference url="https://x.test">**例：**</reference>。\n\n[x]中\n\n[x]: /doc',
        ])
          replay(options, sample.split(''));
      }
    }
  }
});
