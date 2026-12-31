import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Marked, type TokensList } from 'marked';
import { test } from 'vitest';
import { compileGrammar } from '../src/grammar.js';
import { classifyInline } from '../src/inline.js';
import { tokenAt } from './tokens.ts';

const settings = {
  cjkEmphasis: true,
  cjkUrlBoundary: true,
  singleTilde: false,
  tags: { stock: {} },
};

test('a known single tilde and a delimited HTTP link let the next write resume at the mark', () => {
  const source = '预计**改善**，数据为 ~5，详见 https://example.org。';
  const more = '下文 **补充** 和 [详情](https://x.y)';
  const reader = new Marked(createMarkdownExtension(settings));
  const stream = createIncrementalLexer(settings);
  const first = stream.write(source);
  const cost = stream.stats;
  const second = stream.write(more);
  assert.equal(stream.stats.inlineUnits - cost.inlineUnits, ('。' + more).length);
  assert.equal(stream.stats.lexUnits, cost.lexUnits);
  const link = tokenAt(tokenAt(first, 0, 'paragraph').tokens, 3, 'link');
  assert.strictEqual(tokenAt(second, 0, 'paragraph').tokens[3], link);
  assert.deepStrictEqual(first, reader.lexer(source));
  assert.deepStrictEqual(second, reader.lexer(source + more));
});

test('uncertain tilde runs, other addresses and backpedaled URLs stay pending', () => {
  const grammar = compileGrammar(settings);
  const reader = new Marked(grammar.extension);
  for (const suffix of [
    '~',
    '~~x cat',
    'www.x.y。',
    'ftp://x.y。',
    'abc@mail.com。',
    'https://x.y).。',
    'https://x.y/_z。',
  ]) {
    const paragraph = reader.lexer('p **x** ' + suffix)[0];
    assert.ok(paragraph);
    assert.ok(classifyInline(paragraph, grammar)?.pending.endsWith(suffix), suffix);
  }
});

test('later closers, escapes, tags and URL continuations respect the active options', () => {
  for (const singleTilde of [false, true]) {
    for (const cjkUrlBoundary of [false, true]) {
      const options = { ...settings, singleTilde, cjkUrlBoundary };
      const reader = new Marked(createMarkdownExtension(options));
      for (const parts of [
        ['~', '~later', '~~ end'],
        ['~5 cat', '~', ' end'],
        ['\\~5 cat', '~', ' end'],
        ['~5，见 https://x.y', '。', 'www.x.y', '@mail.com'],
        ['https://x.y).。', 'x', '@mail.com'],
        ['https://x.y。', '<stock>~5', '</stock>', '~~x~~'],
        ['~5，见 https://x.y。', '\r', '\nnext', '\n\n[k]: /u'],
      ]) {
        const stream = createIncrementalLexer(options);
        const html = new Marked(createIncrementalLexer(options).extension);
        const history: [TokensList, TokensList][] = [];
        let source = 'p **x** ';
        for (const part of parts) {
          source += part;
          const actual = stream.update(source);
          const expected = reader.lexer(source);
          assert.deepStrictEqual(actual, expected, source);
          assert.equal(html.parse(source), reader.parse(source), source);
          history.push([actual, expected]);
        }
        stream.reset();
        for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
      }
    }
  }
});
