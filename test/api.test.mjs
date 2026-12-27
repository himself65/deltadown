import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Hooks, Marked, marked } from 'marked';
import { createIncrementalLexer } from '../index.js';

const head = 'A | B\n:--- | ---:\n';
const title = '# Example\n\n';
const rows = '| a | one |\n| b | **two** |\n';
const assertSnapshot = (tokens, text) => assert.deepStrictEqual(tokens, marked.lexer(text));

test('reuse completed rows and keep older snapshots readable', () => {
  const stream = createIncrementalLexer();
  const start = title + head + rows;
  const first = stream.write(start);
  const partial = stream.write('| escaped \\');
  const finished = stream.write('| pipe | three |\n');
  const interrupted = stream.write('\n# Next');
  const later = stream.write(' section');
  for (const next of [partial, finished, interrupted, later]) {
    assert.equal(first[0], next[0]);
    assert.equal(first[2].header, next[2].header);
    assert.equal(first[2].rows[0], next[2].rows[0]);
    assert.equal(first[2].rows[1], next[2].rows[1]);
  }
  assert.notEqual(partial[2].rows[2], finished[2].rows[2]);
  assertSnapshot(first, start);
  assertSnapshot(partial, start + '| escaped \\');
  assertSnapshot(later, start + '| escaped \\| pipe | three |\n\n# Next section');
  assert.equal(stream.end(), later);
  assert.ok(stream.stats.tables >= 2);
});

test('definitions invalidate prior tokens, including table cells, even across chunks', () => {
  const a = createIncrementalLexer(),
    b = createIncrementalLexer();
  let text = '[x]\n\n' + head + '1 | [x]\n\n[x]';
  const before = a.write(text);
  const isolated = b.write('[x]');
  const tail = ': /dest "Title"\n';
  const after = a.write(tail);
  assertSnapshot(before, text);
  assertSnapshot(after, text + tail);
  assert.equal(after.links.x.href, '/dest');
  assert.equal(after[2].rows[0][1].tokens[0].href, '/dest');
  assert.equal(b.end(), isolated);
  assertSnapshot(b.end(), '[x]');
  assert.equal(a.stats.fallback, 1);
  a.reset();
  assert.equal(a.stats.writes, 0);
  assertSnapshot(a.end(), '');
  assertSnapshot(a.write('[x]'), '[x]');
});

test('append and replace full snapshots, validate input and handle empty deltas', () => {
  const stream = createIncrementalLexer();
  assertSnapshot(stream.write(''), '');
  for (const text of ['x', 'x\n\n## hello', 'x\n\n## world', 'x', '', '1', '1.', '1. here']) {
    assertSnapshot(stream.update(text), text);
    assert.equal(stream.write(''), stream.end());
  }
  assert.throws(() => stream.write(null), TypeError);
  assert.throws(() => stream.update(42), TypeError);
});

test('an equal raw field is insufficient when an indent changes meaning', () => {
  const stream = createIncrementalLexer();
  const initial = '\n]]>\n  \tcode\n';
  const first = stream.write(initial);
  assertSnapshot(stream.write('---|--'), initial + '---|--');
  assertSnapshot(first, initial);
});

test('plain and fence paths hand control back for ambiguous syntax', () => {
  for (const parts of [
    ['一段', '田野记录', '。', ' **bird**'],
    ['Intro ', 'ww', 'w.', 'example.org'],
    ['~~~ts\n', 'const a = 0\n', '\n', 'ok', '\n~~', '~\n\nnext'],
    ['1', ')', ' item'],
    ['text', ' a', '@example.org'],
    ['one', ' two', '\r', '\n', '\r\n# Next'],
  ]) {
    const stream = createIncrementalLexer();
    let text = '';
    for (const part of parts) assertSnapshot(stream.write(part), (text += part));
  }
});

test('the extension handles parse snapshots, leaving lexer and inline mode alone', async () => {
  const stream = createIncrementalLexer();
  const parser = new Marked(stream.extension);
  assertSnapshot(parser.lexer('**one**'), '**one**');
  assert.equal(stream.stats.writes, 0);
  const other = new Marked(stream.extension);
  for (const text of [head, head + rows, head + rows + 'a | b', 'unrelated']) {
    assert.equal(other.parse(text), marked.parse(text));
    assert.equal(other.parseInline('**x**'), marked.parseInline('**x**'));
    assertSnapshot(stream.end(), text);
  }
  assert.equal(
    await other.parse('unrelated more', { async: true }),
    marked.parse('unrelated more'),
  );
  assert.equal(stream.stats.literals, 1);
});

test('delegate unsupported configurations and token consumers to Marked', () => {
  for (const settings of [{ breaks: true }, { gfm: false }, { pedantic: true }]) {
    const stream = createIncrementalLexer();
    const parser = new Marked(stream.extension);
    assert.equal(parser.parse('one\ntwo', settings), marked.parse('one\ntwo', settings));
    assert.equal(stream.stats.writes, 0);
  }
  for (const extra of [
    { hooks: { provideParser: () => (tokens) => tokens.shift()?.raw } },
    {
      hooks: {
        processAllTokens(tokens) {
          tokens.shift();
          return tokens;
        },
      },
    },
    {
      walkTokens(t) {
        if (t.type === 'text') t.text += '.';
      },
    },
  ]) {
    const stream = createIncrementalLexer();
    const parser = new Marked(stream.extension, extra);
    const reference = new Marked(extra);
    for (const input of [title + 'a', title + 'ab'])
      assert.equal(parser.parse(input), reference.parse(input));
    assert.equal(stream.stats.writes, 0);
  }
});

test('reuses the row object when adding only a terminator', () => {
  const stream = createIncrementalLexer();
  const first = stream.write(head + 'a | b');
  const next = stream.write(' |\nc | d');
  assertSnapshot(next, head + 'a | b |\nc | d');
  assert.equal(first[0].rows[0], next[0].rows[0]);
});

test('a parser installed on the hooks prototype may consume tokens', () => {
  class Consumer extends Hooks {
    provideParser() {
      return (tokens) => tokens.shift()?.raw;
    }
  }
  const stream = createIncrementalLexer();
  const parser = new Marked().setOptions({ hooks: new Consumer() }).use(stream.extension);
  assert.equal(parser.parse(title + 'a'), '# Example');
  assert.equal(parser.parse(title + 'ab'), '# Example');
  assert.equal(stream.stats.writes, 0);
});
