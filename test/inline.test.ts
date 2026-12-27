import assert from 'node:assert/strict';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { test } from 'vitest';
import { tokenAt } from './tokens.js';

function check(chunks: readonly string[]) {
  const stream = createIncrementalLexer();
  let source = '';
  const snapshots = chunks.map((chunk) => {
    source += chunk;
    const actual = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, JSON.stringify(source));
    return { actual, expected };
  });
  assert.deepStrictEqual(stream.end(), marked.lexer(source));
  for (const { actual, expected } of snapshots) assert.deepStrictEqual(actual, expected);
  return snapshots.map(({ actual }) => actual);
}

test('growing paragraphs reuse closed inline spans without mutating older snapshots', () => {
  const paragraphs = check([
    'Intro **one** and _two_ ',
    'with `three` ~~four~~ [five](/a_b) ![six](img) ',
    'and **more',
  ]).map((snapshot) => tokenAt(snapshot, 0, 'paragraph'));
  for (const [i, newer] of paragraphs.entries()) {
    if (i === 0) continue;
    const older = paragraphs[i - 1];
    assert.ok(older);
    assert.notEqual(older, newer);
    for (const [j, token] of older.tokens.slice(0, -1).entries()) {
      assert.equal(newer.tokens[j], token);
    }
    assert.notEqual(older.tokens.at(-1), newer.tokens.at(-1));
  }
});

test('pending openers can change the meaning of later complete spans', () => {
  for (const [open, close] of [
    ['*start **inside** more ', 'end*'],
    ['~~start *inside* more ', 'end~~'],
    ['`start [inside](url) more ', 'end`'],
    ['[start **inside** more ', 'end](page)'],
    ['[start _inside_ more ', 'end][id]\n\n[id]: /page'],
    ['**start __a*b__ ', 'end**'],
    ['**a*b*c *closed* ', 'x**'],
    ['a_b **closed** ', 'c_d'],
    ['word **closing**', '* _next_ *'],
    ['a **b** __c__', '@example.com'],
    ['see www.ex', 'ample.com/~~foo~~'],
    ['here [name](url) ', '"title")'],
    ['x ``a ` b`` ', '`` x'],
  ] as const) {
    check(['First **stable** ', open, ...close.split('')]);
  }
});

test('each UTF-16 prefix matches Marked through markup, entities and block changes', () => {
  for (const tail of [
    '正文 __字__ and ~~gone~~ [ref](a_b) ![alt](src) `👩🏿‍💻` end',
    'a *x* __z__ *😀* _😀_ [x](url "with title") \\*x \\_ \\[',
    'x &#42; `[*_]` **foo_** [a `]`](dest) [b](c(d))',
    'x _ref_ more [id]\n\n[id]: /ref "title"\n',
    'value | right\n--- | ---\na | b\n',
    'now a heading\n===\n\n- item\n',
    'inline <a href="x">www.example.net</a>\r\n\n# Header',
  ]) {
    check(['Start **bold** ', ...tail.split('')]);
  }
});

test('only the unfinished suffix enters the inline lexer', () => {
  const stream = createIncrementalLexer();
  const prefix = 'A **bold** and `code`';
  const tail = ' [description';
  const chunk = '](/example)';
  stream.write(prefix + tail);
  const prior = stream.stats;
  assert.deepStrictEqual(stream.write(chunk), marked.lexer(prefix + tail + chunk));
  assert.equal(stream.stats.lexCalls, prior.lexCalls);
  assert.equal(stream.stats.inlineCalls, prior.inlineCalls + 1);
  assert.equal(stream.stats.inlineUnits - prior.inlineUnits, tail.length + chunk.length);
});

test('seeded combinations of complete and ambiguous syntax match at random boundaries', () => {
  const pieces = [
    ' **one** ',
    ' _a_ ',
    ' ~~two~~ ',
    ' `code` ',
    ' [x](url) ',
    ' ![alt](img) ',
    '***',
    '__',
    '~',
    '``',
    ' [',
    '](',
    ')',
    '\\`',
    'http://',
    'www.',
    '.com',
    'a+b',
    '@host.org',
    '&#42;',
    ' ',
    '🌳',
    '树',
    '!',
    'ab',
    ' **a*b*c ',
    ' __a*b__ ',
  ];
  let seed = 124331;
  const pick = (n: number) => {
    seed = (Math.imul(1664525, seed) + 1013904223) >>> 0;
    return Math.floor((seed / 2 ** 32) * n);
  };
  function piece(limit = pieces.length) {
    const value = pieces[pick(limit)];
    assert.ok(value !== undefined);
    return value;
  }
  for (let i = 0; i < 128; i++) {
    const text = Array.from({ length: 15 }, () => piece()).join('');
    const chunks = [`Prose${piece(6)}`];
    for (let cursor = 0; cursor < text.length; ) {
      const size = 1 + pick(16);
      chunks.push(text.slice(cursor, cursor + size));
      cursor += size;
    }
    check(chunks);
  }
});

test('dense prose advances over closed spans but keeps emphasis before an email live', () => {
  const stream = createIncrementalLexer();
  const text =
    'Check **入口**. Use \\* and ``mixed `ticks` inside`` then <em>this</em> and ***that***, plus ';
  stream.write(text);
  const tail = 'a [draft] at https://example.org. ';
  assert.deepEqual(stream.write(tail), marked.lexer(text + tail));
  assert.ok(stream.stats.inlineUnits > 0 && stream.stats.inlineUnits < text.length);
  check(['A _a@b.org ', 'z_']);
  check(['A [left **inside** label ', 'tail](https://example.org)']);
  check(['Text <a href="x">sample ', 'https://example.org', '</a> end']);
});

test('close a paragraph at a verified blank line and lex only the unsettled text', () => {
  const stream = createIncrementalLexer();
  const stable = 'First **visit** and [notes](/a)';
  const start = `${stable} *before`;
  const first = stream.write(start);
  const prior = stream.stats;
  const delta = ' lunch*';
  const next = '## Schedule';
  const second = stream.write(`${delta}\n\n${next}`);
  const before = tokenAt(first, 0, 'paragraph');
  const closed = tokenAt(second, 0, 'paragraph');
  assert.deepStrictEqual(first, marked.lexer(start));
  assert.deepStrictEqual(second, marked.lexer(`${start}${delta}\n\n${next}`));
  assert.equal(closed.tokens[1], before.tokens[1]);
  assert.equal(closed.tokens[3], before.tokens[3]);
  assert.equal(stream.stats.lexUnits - prior.lexUnits, next.length);
  assert.equal(stream.stats.inlineUnits - prior.inlineUnits, ' *before lunch*'.length);
  const later = stream.write(' for tomorrow');
  assert.equal(later[0], closed);
});

test('reuse an unchanged paragraph across an empty delta and recover for a late definition', () => {
  const stream = createIncrementalLexer();
  const start = 'Read **more** about [notes]';
  const first = stream.write(start);
  const second = stream.write('\r\n\r\nNext');
  assert.equal(second[0], first[0]);
  const src = `${start}\n\nNext\n\n[notes]: /new`;
  stream.write('\n\n[notes]');
  const third = stream.write(': /new');
  assert.deepStrictEqual(third, marked.lexer(src));
  assert.notEqual(third[0], first[0]);
  assert.deepStrictEqual(first, marked.lexer(start));
});

test('plain endings do not require a second block read, even with several short paragraphs', () => {
  const stream = createIncrementalLexer();
  const first = stream.write('A **bold** idea');
  const prior = stream.stats;
  const chunks = [' has', ' value.\n\nThe', ' next\n\nTwo\n\nThree', ' more\n\nDone'];
  const tokens = stream.write(chunks.join(''));
  assert.deepStrictEqual(tokens, marked.lexer(`A **bold** idea${chunks.join('')}`));
  assert.equal(tokenAt(tokens, 0, 'paragraph').tokens[1], tokenAt(first, 0, 'paragraph').tokens[1]);
  stream.reset();
  stream.write('A **bold** idea');
  for (const c of chunks) stream.write(c);
  assert.deepStrictEqual(stream.end(), tokens);
  assert.equal(stream.stats.lexUnits, prior.lexUnits);
  assert.equal(stream.stats.inlineUnits, prior.inlineUnits);
});

test('ambiguous newlines, anchor state and split URLs still go through the stock rules', () => {
  for (const tail of [
    [' text\n', '\n# heading'],
    [' now\n===', '\n\nend'],
    ['\n\n  indented', '\n\nmore'],
    [' <a href="/">\n\nwww.example.com', '</a>'],
    [' ww', 'w.example.net\n\nNext'],
    [' \\', '*literal*\n\nNext'],
    [' text\n\n\n', '\n---'],
  ])
    check(['Read **this** first', ...tail]);
});
