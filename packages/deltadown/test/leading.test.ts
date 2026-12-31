import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Marked, type TokensList } from 'marked';
import { test } from 'vitest';

const cjk = { cjkEmphasis: true, cjkUrlBoundary: true, tags: { stock: {} } };

function replay(parts: string[], options?: typeof cjk) {
  const full = options ? new Marked(createMarkdownExtension(options)) : new Marked();
  const stream = createIncrementalLexer(options);
  const renderer = new Marked(createIncrementalLexer(options).extension);
  const history: [TokensList, TokensList][] = [];
  let source = '';
  for (const part of parts) {
    source += part;
    const actual = stream.write(part);
    const expected = full.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(renderer.parse(source), full.parse(source), source);
    history.push([actual, expected]);
  }
  const stats = stream.stats;
  stream.reset();
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
  return stats;
}

test('leading stars stay tentative through literal, emphasis and strong snapshots', () => {
  for (const options of [undefined, cjk]) {
    for (const body of ['A', '中 1', 'é', 'カ가', '𠀀', 'Café 42']) {
      for (const parts of [
        [`- **${body}`, '*', '* text'],
        [`- **${body}*`, '* text'],
      ]) {
        const stats = replay(parts, options);
        assert.equal(stats.spanJobs, 1, parts[0]);
        assert.equal(stats.inlineCalls, 0, parts[0]);
      }
      replay([`**${body}`, '*', '*。'], options);
      replay(['- **A** text', '\n- **' + body, '*', '*说明'], options);
    }
  }
});

test('a leading pair delegates mixed syntax and preserves the surrounding context', () => {
  for (const options of [undefined, cjk]) {
    for (const body of [
      '',
      ' a',
      'a ',
      'a  b',
      '[a]',
      'a@b.io',
      'www.example.com',
      '[a](/go)',
      'a-b',
      'e\u0301',
    ]) {
      const stats = replay([`- **${body}*`], options);
      assert.equal(stats.spanJobs, 0, body);
    }
    for (const before of [
      '中',
      'x',
      '<a href="/x">',
      '<a href="/x">\n\n',
      '<a href="/x">x</a>',
      '<code>\n\n',
      '<stock>x</stock>',
      '[x](/u)',
      '- [ ] ',
      '| a |\n|---|\n| ',
    ]) {
      replay([before, '**中', '*', '* text'], options);
    }
    replay(['- **user', '@example.com', '**'], options);
  }
});
