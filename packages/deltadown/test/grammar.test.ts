import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension, type MarkdownOptions } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';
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

test('a www. address can follow a CJK character or full-width punctuation', () => {
  const reader = new Marked(createMarkdownExtension({ cjkUrlBoundary: true }));
  const link = (href: string, text = href) => `<a href="${href}">${text}</a>`;
  const www = link('http://www.example.com', 'www.example.com');
  for (const [text, html] of [
    ['见https://example.com（官网）', `见${link('https://example.com')}（官网）`],
    ['见 www.example.com（官网）', `见 ${www}（官网）`],
    ['见www.example.com（官网）', `见${www}（官网）`],
    ['（www.example.com）', `（${www}）`],
    ['𠀀www.example.com', `𠀀${www}`],
    ['ひwww.example.com', `ひ${www}`],
    ['サーwww.example.com', `サー${www}`],
    ['한www.example.com', `한${www}`],
    ['awww.example.com', 'awww.example.com'],
    ['见awww.example.com', '见awww.example.com'],
    ['awww.example.com/a@b.com', `awww.example.com/${link('mailto:a@b.com', 'a@b.com')}`],
    ['見éwww.example.com', '見éwww.example.com'],
    ['见www.', '见www.'],
    ['[见www.example.com](/u)', link('/u', '见www.example.com')],
    ['`见www.example.com`', '<code>见www.example.com</code>'],
  ] as const)
    assert.equal(reader.parseInline(text), html, text);
  for (const mark of '。．，、？！：；（）【】「」『』〈〉《》“”‘’［］～…—')
    assert.equal(reader.parseInline(`${mark}www.example.com`), mark + www);
  for (const text of ['见www.example.com（官网）', '（www.example.com）'])
    for (const options of [{}, { cjkEmphasis: true, singleTilde: false }])
      assert.equal(new Marked(createMarkdownExtension(options)).parseInline(text), text);
});

test('every split of a www. address gives the tokens of a full parse', () => {
  const address = 'www.a.io';
  for (const options of [
    { cjkUrlBoundary: true },
    { cjkUrlBoundary: true, cjkEmphasis: true, singleTilde: false, tags: { stock: {} } },
    {},
  ]) {
    for (const [before, after] of [
      ['见', '（官网）'],
      ['中文（', '）中文'],
      ['中文，', '。\n'],
      ['中文 **重**', '，中'],
      ['中文 `code`，', '，中'],
      ['一行\n见', '，中\n二行'],
      ['- 甲\n- 见', '，中\n- 乙'],
      ['> 见', '，中\n> 乙'],
      ['# 见', '，中\n'],
      ['| 甲 |\n| - |\n| 见', '，中 |\n'],
      ['中<stock>', '</stock>，中'],
      ['中<stock>甲</stock>（', '）中'],
      ['中a', '，中'],
    ] as const) {
      const text = before + address + after;
      const from = before.length;
      for (let i = from; i <= from + 4; i++)
        for (let j = i; j <= from + 4; j++)
          replay(
            options,
            [text.slice(0, i), text.slice(i, j), text.slice(j)].filter((chunk) => chunk),
          );
      replay(options, text.split(''));
    }
    // A later address must not change how the word before it was read.
    replay(options, ['awww.x**b**', '/a_b', '@b.com']);
    replay(options, 'awww.x**b**/a_b@b.com，见www.a.io'.split(''));
  }
});

test('an address with an escape in its name is one link, as in Marked', () => {
  const extension = createMarkdownExtension({ cjkUrlBoundary: true });
  const reader = new Marked(extension);
  const mail = (address: string) => `<a href="mailto:${address}">${address}</a>`;
  for (const [text, html] of [
    ['见 a\\_b@c.io，中', `见 ${mail('a_b@c.io')}，中`],
    ['见a\\.b@c.io。', `见${mail('a.b@c.io')}。`],
    ['（a_b\\+c\\-d@e.io）', `（${mail('a_b+c-d@e.io')}）`],
    ['C:\\a\\_b@c.io', `C:\\${mail('a_b@c.io')}`],
    // Marked ends the text before such a name too, but takes what follows for a website.
    ['éwww.a\\_b@c.io', 'é<a href="http://www.a%5C_b@c.io">www.a\\_b@c.io</a>'],
    ['见\\_b@c.io', `见_${mail('b@c.io')}`],
    ['见 a\\*b@c.io', `见 a*${mail('b@c.io')}`],
    ['见 a\\_b c@d.io', `见 a_b ${mail('c@d.io')}`],
    ['见 a\\_b@c', '见 a_b@c'],
    ['[a\\_b@c.io](/u)', '<a href="/u">a_b@c.io</a>'],
    ['`a\\_b@c.io`', '<code>a\\_b@c.io</code>'],
  ] as const) {
    assert.equal(reader.parseInline(text), html, text);
    assert.equal(marked.parseInline(text), html, text);
  }
  // Only the option ends a URL at full-width punctuation.
  assert.equal(
    reader.parseInline('https://a.io，b\\_c@d.io'),
    `<a href="https://a.io">https://a.io</a>，${mail('b_c@d.io')}`,
  );
  assert.equal(new Marked(extension, { gfm: false }).parseInline('见 a\\_b@c.io'), '见 a_b@c.io');
});

test('every split of an address with an escape in its name gives the tokens of a full parse', () => {
  const address = 'a\\_b@c.io';
  for (const options of [
    { cjkUrlBoundary: true },
    { cjkUrlBoundary: true, cjkEmphasis: true, singleTilde: false, tags: { stock: {} } },
  ])
    for (const [before, after] of [
      ['见', '，中'],
      ['中文 **重** ', '。\n'],
      ['一行\n见 ', '，中\n二行'],
      ['- 甲\n- 见 ', '，中\n- 乙'],
      ['> 见 ', '，中\n> 乙'],
      ['| 甲 |\n| - |\n| 见 ', '，中 |\n'],
      ['中<stock>甲</stock> ', '，中'],
    ] as const) {
      const text = before + address + after;
      for (let at = before.length; at <= before.length + address.length; at++)
        replay(options, [text.slice(0, at), text.slice(at)]);
      replay(options, text.split(''));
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
          '中**提示：**后 5~6，7~8，~~旧~~。https://example.org/a，继续，见www.x.test（文）',
          '> x_：a_\n> 甲**例：**乙\n\n- ~x~ **提示：**后\n- https://example.org/a，文',
          '|甲|乙|\n|-|-|\n|~x~|https://x.test/a，文|\n|**是：**中|<stock>EXM</stock>|',
          '见 <reference url="https://x.test">**例：**</reference>。\n\n[x]中\n\n[x]: /doc',
        ])
          replay(options, sample.split(''));
      }
    }
  }
});
