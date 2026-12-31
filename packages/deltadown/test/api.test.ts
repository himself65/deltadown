import assert from 'node:assert/strict';
import { createIncrementalLexer, type IncrementalLexer, type LexerStats } from 'deltadown';
import { Hooks, Marked, type MarkedExtension, marked, type Token, type TokensList } from 'marked';
import { expect, expectTypeOf, test, vi } from 'vitest';
import { tokenAt } from './tokens.js';

const head = 'A | B\n:--- | ---:\n';
const title = '# Example\n\n';
const rows = '| a | one |\n| b | **two** |\n';
const assertSnapshot = (tokens: TokensList, text: string) => {
  assert.deepStrictEqual(tokens, marked.lexer(text));
};

test('a version of Marked with fast paths gives no message', () => {
  const warn = vi.spyOn(console, 'warn');
  assert.equal(createIncrementalLexer().incremental, true);
  createIncrementalLexer({ math: true }).write('$$a$$');
  expect(warn).not.toHaveBeenCalled();
  warn.mockRestore();
});

test('reuse completed rows and keep older snapshots readable', () => {
  const stream = createIncrementalLexer();
  const start = title + head + rows;
  const first = stream.write(start);
  const partial = stream.write('| escaped \\');
  const finished = stream.write('| pipe | three |\n');
  const interrupted = stream.write('\n# Next');
  const later = stream.write(' section');
  const original = tokenAt(first, 2, 'table');
  for (const next of [partial, finished, interrupted, later]) {
    const current = tokenAt(next, 2, 'table');
    assert.equal(first[0], next[0]);
    assert.equal(original.header, current.header);
    assert.equal(original.rows[0], current.rows[0]);
    assert.equal(original.rows[1], current.rows[1]);
  }
  assert.notEqual(tokenAt(partial, 2, 'table').rows[2], tokenAt(finished, 2, 'table').rows[2]);
  assertSnapshot(first, start);
  assertSnapshot(partial, `${start}| escaped \\`);
  assertSnapshot(later, `${start}| escaped \\| pipe | three |\n\n# Next section`);
  assert.equal(stream.end(), later);
  assert.ok(stream.stats.tables >= 2);
});

test('definitions invalidate prior tokens, including table cells, even across chunks', () => {
  const a = createIncrementalLexer();
  const b = createIncrementalLexer();
  const text = `[x]\n\n${head}1 | [x]\n\n[x]`;
  const before = a.write(text);
  const isolated = b.write('[x]');
  const tail = ': /dest "Title"\n';
  const after = a.write(tail);
  assertSnapshot(before, text);
  assertSnapshot(after, text + tail);
  assert.equal(after.links.x?.href, '/dest');
  const cell = tokenAt(after, 2, 'table').rows[0]?.[1];
  assert.ok(cell);
  assert.equal(tokenAt(cell.tokens, 0, 'link').href, '/dest');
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
  // @ts-expect-error JavaScript callers may pass a null chunk.
  assert.throws(() => stream.write(null), TypeError);
  // @ts-expect-error Numeric snapshots must also be rejected at runtime.
  assert.throws(() => stream.update(42), TypeError);
});

test('compare the whole raw prefix before appending a snapshot', () => {
  const lead = '正文 '.repeat(256);
  const tail = ' still here'.repeat(64);
  const first = `${lead}A${tail}`;
  const changed = `${lead}B${tail}`;
  for (const options of [undefined, { math: true, footnotes: true }]) {
    const stream = createIncrementalLexer(options);
    const original = stream.write(first);
    for (const src of [
      first,
      `${changed}!`,
      changed,
      `${changed}\r`,
      `${changed}\r\n\ud83d`,
      `${changed}\r\n😀`,
      `${changed}\r\n😁`,
      '',
    ]) {
      assertSnapshot(stream.update(src), src);
    }
    assertSnapshot(original, first);
  }
});

test('an equal raw field is insufficient when an indent changes meaning', () => {
  const stream = createIncrementalLexer();
  const initial = '\n]]>\n  \tcode\n';
  const first = stream.write(initial);
  assertSnapshot(stream.write('---|--'), `${initial}---|--`);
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
    for (const part of parts) {
      text += part;
      assertSnapshot(stream.write(part), text);
    }
  }
});

test('the extension handles parse snapshots, leaving lexer and inline mode alone', async () => {
  const stream = createIncrementalLexer();
  const parser = new Marked(stream.extension);
  assertSnapshot(parser.lexer('**one**'), '**one**');
  assert.equal(stream.stats.writes, 0);
  const other = new Marked(stream.extension);
  for (const text of [head, head + rows, `${head + rows}a | b`, 'unrelated']) {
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
  const consumers: MarkedExtension[] = [
    { hooks: { provideParser: () => (tokens: Token[]) => tokens.shift()?.raw ?? '' } },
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
        if (t.type === 'text') t.text = `${String(t.text)}.`;
      },
    },
  ];
  for (const extra of consumers) {
    const stream = createIncrementalLexer();
    const parser = new Marked(stream.extension, extra);
    const reference = new Marked(extra);
    for (const input of [`${title}a`, `${title}ab`])
      assert.equal(parser.parse(input), reference.parse(input));
    assert.equal(stream.stats.writes, 0);
  }
});

test('reuses the row object when adding only a terminator', () => {
  const stream = createIncrementalLexer();
  const first = stream.write(`${head}a | b`);
  const next = stream.write(' |\nc | d');
  assertSnapshot(next, `${head}a | b |\nc | d`);
  assert.equal(tokenAt(first, 0, 'table').rows[0], tokenAt(next, 0, 'table').rows[0]);
});

test('a parser installed on the hooks prototype may consume tokens', () => {
  class Consumer extends Hooks {
    override provideParser() {
      return (tokens: Token[]) => tokens.shift()?.raw ?? '';
    }
  }
  const stream = createIncrementalLexer();
  const parser = new Marked().setOptions({ hooks: new Consumer() }).use(stream.extension);
  assert.equal(parser.parse(`${title}a`), '# Example');
  assert.equal(parser.parse(`${title}ab`), '# Example');
  assert.equal(stream.stats.writes, 0);
});

test('the package exposes typed snapshots, stats and a Marked extension', () => {
  const stream = createIncrementalLexer();
  expectTypeOf(stream).toEqualTypeOf<IncrementalLexer>();
  expectTypeOf(stream.write('hello')).toEqualTypeOf<TokensList>();
  expectTypeOf(stream.update('hello world')).toEqualTypeOf<TokensList>();
  expectTypeOf(stream.end()).toEqualTypeOf<TokensList>();
  expectTypeOf(stream.stats).toEqualTypeOf<Readonly<LexerStats>>();
  expectTypeOf(stream.extension).toEqualTypeOf<MarkedExtension>();
});

test('repeated previews and a later replacement preserve retained snapshots and counters', () => {
  const stream = createIncrementalLexer();
  const original = `${title}[x]\n\n[x]: /old`;
  const snapshot = stream.update(original);
  const stats = stream.stats;
  assert.equal(stream.update(original), snapshot);
  assert.deepStrictEqual(stream.stats, stats);
  assertSnapshot(stream.write('er'), `${original}er`);
  assert.equal(stats.writes, 1);
  assert.equal(stream.stats.writes, 2);
  assertSnapshot(stream.update('[x]'), '[x]');
  assert.equal(stream.stats.writes, 1);
  assertSnapshot(snapshot, original);
});

test('parse returns the same HTML across split CRLF, table rows and a late reference', () => {
  const stream = createIncrementalLexer();
  const parser = new Marked(stream.extension);
  let prefix = '';
  for (const chunk of [head, 'a | [ref]\r', '\n', 'c | d', '\n\n[ref]', ': /path', ' "Title"']) {
    prefix += chunk;
    assert.equal(parser.parse(prefix), marked.parse(prefix));
    assertSnapshot(stream.end(), prefix);
  }
  assert.ok(stream.stats.tables > 0);
  assert.ok(stream.stats.fallback > 0);
});

test('uses the table rule and only lexes new formatted values in a continuing table', () => {
  const stream = createIncrementalLexer();
  stream.write(head);
  const prior = stream.stats;
  const line = 'a \\| b | **one!**\n';
  const a = stream.write(line);
  const first = stream.stats;
  const b = stream.write(line);
  assertSnapshot(b, head + line + line);
  assert.equal(first.lexCalls, prior.lexCalls);
  assert.ok(first.tableUnits > prior.tableUnits);
  assert.ok(first.inlineCalls > prior.inlineCalls);
  assert.equal(stream.stats.inlineCalls, first.inlineCalls);
  assert.equal(tokenAt(a, 0, 'table').rows[0], tokenAt(b, 0, 'table').rows[0]);
  assertSnapshot(a, head + line);
});

test('exiting a table on a blank line bypasses recognition and preserves completed rows', () => {
  const stream = createIncrementalLexer();
  const src = `${head + rows}| c | **last`;
  const first = stream.write(src);
  const previous = stream.stats;
  const delta = '** |\n\nNext **paragraph**';
  const second = stream.write(delta);
  assertSnapshot(second, src + delta);
  assertSnapshot(first, src);
  const table = tokenAt(first, 0, 'table');
  const closed = tokenAt(second, 0, 'table');
  assert.equal(closed.header, table.header);
  assert.equal(closed.rows[0], table.rows[0]);
  assert.equal(closed.rows[1], table.rows[1]);
  assert.notEqual(closed.rows[2], table.rows[2]);
  assert.equal(stream.stats.tableUnits, previous.tableUnits);
  assert.ok(stream.stats.lexUnits - previous.lexUnits < src.length + delta.length);
});

test('whole-source calls include interrupted empty tables after newline normalization', () => {
  for (const initial of ['x\n:-\n', 'x\r\n:-\r']) {
    const s = createIncrementalLexer();
    const interruption = initial.endsWith('\r') ? '\n\r\nText' : '\nText';
    assertSnapshot(s.write(initial), initial);
    assertSnapshot(s.write(interruption), initial + interruption);
    assert.equal(s.stats.full, 2);
    s.reset();
    s.write('x\n:-\nuntouched\n');
    s.write('\nText');
    assert.equal(s.stats.full, 1);
  }
});
