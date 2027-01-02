import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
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
  const chunk = '](/example "title")';
  stream.write(prefix + tail);
  const prior = stream.stats;
  assert.deepStrictEqual(stream.write(chunk), marked.lexer(prefix + tail + chunk));
  assert.equal(stream.stats.lexCalls, prior.lexCalls);
  assert.equal(stream.stats.inlineCalls, prior.inlineCalls + 1);
  assert.equal(
    stream.stats.inlineUnits - prior.inlineUnits,
    tail.trimStart().length + chunk.length,
  );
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

test('an underscore before a star stays open for a later underscore', () => {
  check(['a_*"* b', '_']);
  check(['see x_*"q"* now', ' or_ later']);
  check(['a__**.b** c', '__']);
  check(['a_*.e*![i](/i) ', 'b _u_ c']);
  check(['one\ntwo_*"* b ', 'c_ d']);
  check(['- a_*"* b ', 'c_ d']);
});

test('an indented line drops the space after a line separator', () => {
  check([' *q* a\u2028', ' b']);
  check([' *q* a', '\u2028', ' b ', 'c']);
  check(['x\n\n  *q* a \u2029 ', ' b', '\n\nc']);
  check(['*q* a\u2028', ' b']);
});

test('a line with a control character at its start does the same', () => {
  check(['\u0001*q* a\u2028', ' b']);
  check(['\u0001a', 'b', '\u2028 b', ' c']);
  check(['x\n\n\u001fa b c ', 'd e', ' f\u2029', ' b']);
  check(['!a b c ', 'd e', ' f\u2029', ' b']);
});

test('the unfinished link below a line of links does the same', () => {
  check(['[a](http://b)\n[\u2028 ', 'c']);
  check(['[a](http://b)\n[a](http://b) ', '[c\u2028', ' ', 'd](http://e)']);
  check(['![a](https://b.c/d.svg)\n![e](https://f.g/h.svg) ', '[Docs\u2029 and ', 'more']);
  check(['[a](http://b) [c\u2028', ' ', 'd']);
});

test('close a paragraph at a verified blank line and lex only the unsettled text', () => {
  const stream = createIncrementalLexer();
  const stable = 'First **visit** and [notes](/a)';
  const start = `${stable} *before`;
  const first = stream.write(start);
  const prior = stream.stats;
  const delta = ' lunch today!*';
  const next = '## Schedule ###';
  const second = stream.write(`${delta}\n\n${next}`);
  const before = tokenAt(first, 0, 'paragraph');
  const closed = tokenAt(second, 0, 'paragraph');
  assert.deepStrictEqual(first, marked.lexer(start));
  assert.deepStrictEqual(second, marked.lexer(`${start}${delta}\n\n${next}`));
  assert.equal(closed.tokens[1], before.tokens[1]);
  assert.equal(closed.tokens[3], before.tokens[3]);
  assert.equal(stream.stats.lexUnits - prior.lexUnits, next.length);
  assert.equal(stream.stats.inlineUnits - prior.inlineUnits, '*before lunch today!*'.length);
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

test('simple lines and pending tail use no Marked calls and preserve the last stable span', () => {
  const stream = createIncrementalLexer();
  let source = '# Plan\n\n> Take **notes**\n\nRead *one* ~~old~~ `code` [two words](/a/';
  const first = stream.write(source);
  assert.deepStrictEqual(first, marked.lexer(source));
  const old = tokenAt(first, 4, 'paragraph');
  const suffix = '2) done.\n\n## Next\n';
  const completed = stream.write(suffix);
  assert.deepStrictEqual(first, marked.lexer(source));
  source += suffix;
  assert.deepStrictEqual(completed, marked.lexer(source));
  assert.equal(tokenAt(completed, 4, 'paragraph').tokens[5], old.tokens[5]);
  assert.equal(completed[2], first[2]);
  assert.equal(stream.stats.lexCalls + stream.stats.inlineCalls, 0);
});

test('unresolved references and unsupported syntax fall back without leaking partial tokens', () => {
  for (const input of [
    '### [two words](/page/',
    '> Item *one* and \\*two*',
    'See **one** then **nested *words* here**',
    'See **one** then www.site.test',
    'Read **one** then ![image](/file)',
    'Use <a>**one**</a>',
    '## Title ###',
    '> Title\n> next',
    'Text\n===',
    'A **one**\n\n   indented',
  ]) {
    const stream = createIncrementalLexer();
    assert.deepStrictEqual(stream.write(input), marked.lexer(input), input);
    assert.equal(stream.stats.lexCalls + stream.stats.inlineCalls, 1, input);
  }
});

test('a simple open line still admits reclassification at any later write', () => {
  check(['Read **two** ', '[notes]', '\n\n[notes]', ': /url']);
  check(['Read *two*', '\n', '===', '\n\n> Quote', '\n> continuation']);
  check(['Name | **value**', '\n--', '- | ---\n', 'a | b']);
  check(['## **Heading**\n\n> Quote', '\n', '\n> Another', '\n\n## New', ' ###']);
  check(['Read **one** with [some', ' label](/a/', '1) now', ' and [open](/a']);
});

test('delegate only the unsupported inline contents and the following list', () => {
  for (const body of [
    '从**相册**开始，见 [插图](/path?x=2)。',
    '从**相册**开始，见 [插图](/path?x=2 "标题")。',
  ]) {
    const stream = createIncrementalLexer();
    const list = '- item\n- second';
    const source = `## 开始\n\n${body}\n\n${list}`;
    assert.deepStrictEqual(stream.write(source), marked.lexer(source));
    assert.equal(stream.stats.lexUnits, list.length);
    assert.equal(stream.stats.inlineUnits, body.includes('"') ? body.length : 0);
  }
  check(['Early\n\n> Text\n\n<a href="x">link', '\n\nwww.site.test', '</a>']);
});

test('append literal words after an unmatched run until its closing syntax arrives', () => {
  for (const mark of ['*', '**', '~~', '`']) {
    const stream = createIncrementalLexer();
    const first = `Write ${mark}draft`;
    const old = stream.write(first);
    let source = first;
    for (const part of [' text', ' plus', ' 中文', ' words']) {
      source += part;
      assert.deepStrictEqual(stream.write(part), marked.lexer(source));
    }
    assert.equal(stream.stats.literals, 4);
    assert.deepStrictEqual(stream.write(mark), marked.lexer(source + mark));
    assert.deepStrictEqual(old, marked.lexer(first));
    check([first, ' www', '.example.org', mark, '\n===']);
  }
  check(['See [link](/page', ')', ' **open', '*', '*']);
});

test('ATX heading tails keep spaces outside text until a word confirms them', () => {
  const stream = createIncrementalLexer();
  let source = '## Topic';
  const first = stream.write(source);
  for (const part of ['  ', ' ', '今天 ', '  ', 'www']) {
    source += part;
    assert.deepStrictEqual(stream.write(part), marked.lexer(source));
  }
  assert.equal(stream.stats.literals, 5);
  assert.deepStrictEqual(stream.write('.example.org'), marked.lexer(`${source}.example.org`));
  assert.deepStrictEqual(first, marked.lexer('## Topic'));
  for (const start of ['## Topic', '### Name ###', 'Setext\n===', '## Name\n', '#\tText']) {
    check([start, ' and more', ' ', '#', '#', ' new', '\n\nNext']);
  }
});

test('queued cells keep their destination arrays and delegate markup and links', () => {
  const stream = createIncrementalLexer();
  const src = '名称 | Note | Price\n--- | --- | ---\n纸 | **fold** | 2\n笔 | [ink] | 3';
  const before = stream.write(src);
  assert.deepStrictEqual(before, marked.lexer(src));
  assert.equal(stream.stats.plainJobs, 7);
  const def = '\n\n[ink]: /blue';
  assert.deepStrictEqual(stream.write(def), marked.lexer(src + def));
  assert.deepStrictEqual(before, marked.lexer(src));
  stream.reset();
  assert.equal(stream.stats.plainJobs, 0);
});

test('queued text preserves task checkboxes, anchor state, hard breaks and syntax', () => {
  for (const source of [
    '- [ ] See **[name](/x)**\n- *[a **link**](/path)*\n- [x] Done',
    '- [x] First\n- [ ] Second\n- 第三条',
    '- First line  \n  next\n  - Plain\n  - *Also* here',
    '> Line one  \n> Line two\n>\n> Last',
    'a | b\n--- | ---\n<a href="/"> | word\nwww.example.org | </a>\nnext | www.example.org',
    'a | b\n--- | ---\n<code> | one\n中文 | </code>\n&#65; | A\\|B',
    '- [x](link)\n- nice@example.org\n- https://example.org\n- mailto:name@example.org',
    '- 👩🏿‍💻\n- a\u2028b\u2029c\n- &amp;\n- 尾',
  ]) {
    check([source, '\n\nNext']);
    check(source.split(''));
  }
});

test('unspaced CJK formatting and simple paths keep their complete stock token shapes', () => {
  for (const source of [
    '从**中间那一页**开始记录。',
    '確認[番号](/guide?lang=ja)後，請繼續。',
    '表の`p03-A`番は *夏末的花园*。把 ~~1988~~ 改成其他数字。',
    '먼저**소개**를 읽고[다음](/a)으로。',
    '比較 `12 × 18 cm` 和 `8 × 6 cm`。',
  ]) {
    const stream = createIncrementalLexer();
    assert.deepStrictEqual(stream.write(source), marked.lexer(source));
    assert.equal(stream.stats.lexCalls + stream.stats.inlineCalls, 0, source);
    check([...source.split(''), '\n\nNext']);
  }

  for (const source of [
    '看[图](/path?q=a&x=b)再走',
    '看![图](/path)再走',
    '比较**空 格 **开始',
    '来源**含有*嵌套*的部分**引用',
    '文字` a `文字',
    '文字~~横线~~~文字',
    '文字[图例](/path "title")文字',
    '先<a>**粗体**字',
    '来自[图例][key]\n\n[key]: /map',
    '地址 www.example.org/**text**后面',
  ])
    check(source.split(''));
});

test('reuse complete inline links while delegating the pending separator and label together', () => {
  const a = '[![Status report](https://img.example/b.svg?color=A&v=3)](https://example/a)';
  const b = '![第二张](https://example/b)';
  for (const space of [' ', '\n', '\r\n', ' | ']) {
    const stream = createIncrementalLexer();
    const first = stream.write(a);
    const link = tokenAt(first, 0, 'paragraph').tokens[0];
    const partial = stream.write(space + b.slice(0, 4));
    assert.equal(tokenAt(partial, 0, 'paragraph').tokens[0], link);
    const complete = stream.write(b.slice(4));
    assert.equal(tokenAt(complete, 0, 'paragraph').tokens[0], link);
    assert.deepStrictEqual(first, marked.lexer(a));
    assert.deepStrictEqual(partial, marked.lexer(a + space + b.slice(0, 4)));
    assert.deepStrictEqual(complete, marked.lexer(a + space + b));
    assert.equal(stream.stats.lexCalls, 0);
    assert.equal(stream.stats.inlineCalls, 1);
    const split = createIncrementalLexer();
    const original = tokenAt(split.write(a), 0, 'paragraph').tokens[0];
    let src = a;
    for (const unit of space + b) {
      src += unit;
      const snapshot = split.write(unit);
      assert.deepStrictEqual(snapshot, marked.lexer(src));
      assert.equal(tokenAt(snapshot, 0, 'paragraph').tokens[0], original);
    }
    assert.equal(split.stats.lexCalls, 0);
    check([a, space, ...Array.from(b), '\n', '\nNext']);
  }
});

test('a link paragraph can acquire block syntax or a late destination', () => {
  const a = '[one](https://one.test)';
  for (const parts of [
    [' | [two](https://two.test)', '\n--', '-|---\nx | y'],
    ['\n', '===', '\n\nNext'],
    [' [two]', '\n\n[two]', ': /dest'],
    ['\n[reference]', ': /url\n\n[reference]'],
    ['\n[<code>x]', '(https://example.org)', '\n\n[other]'],
    ['\n[x](http://a(b', '))'],
    ['\n[**two**](https://a "title")'],
    ['\n![x](http://a) ', ' ', '\nnext'],
  ])
    check([a, ...parts]);
});

test('a formatted list tail preserves completed siblings and inline spans across trimmed spaces', () => {
  for (const gap of ['\n', '\n\n']) {
    for (const label of ['**Important**', '`code`', '[x](/u)', 'See *notes*']) {
      let source = `- first${gap}- ${label} more`;
      const stream = createIncrementalLexer();
      const initial = stream.write(source);
      const original = marked.lexer(source);
      const list = tokenAt(initial, 0, 'list');
      const settled = list.items[1]?.tokens[0];
      assert.ok(settled && 'tokens' in settled && settled.tokens);
      const calls = stream.stats.lexCalls;
      for (const chunk of [' ', ' ', 'notes with `code`', ' **pending', '** now']) {
        source += chunk;
        const snapshot = stream.write(chunk);
        assert.deepStrictEqual(snapshot, marked.lexer(source));
        assert.deepStrictEqual(initial, original);
        const fresh = tokenAt(snapshot, 0, 'list');
        assert.strictEqual(fresh.items[0], list.items[0]);
        const block = fresh.items[1]?.tokens[0];
        assert.ok(block && 'tokens' in block && block.tokens);
        assert.strictEqual(block.tokens[0], settled.tokens[0]);
        assert.equal(stream.stats.lexCalls, calls);
      }
      check([source, '\n  - nested', '\n\n[x]: /late']);
    }
  }
});

test('a pending LF retains settled spans until a later line changes the block', () => {
  const stream = createIncrementalLexer();
  const first = 'A **plan** for us  ';
  const initial = stream.write(first);
  const bold = tokenAt(initial, 0, 'paragraph').tokens[1];
  const prior = stream.stats;
  let source = first;
  for (const chunk of ['\r', '\nNext *word', '\ncontinued*', '\n']) {
    source += chunk;
    const snapshot = stream.write(chunk);
    assert.deepStrictEqual(snapshot, marked.lexer(source));
    assert.equal(tokenAt(snapshot, 0, 'paragraph').tokens[1], bold);
    assert.equal(stream.stats.lexCalls, prior.lexCalls);
  }
  assert.deepStrictEqual(stream.write('---'), marked.lexer(`${source}---`));
  tokenAt(stream.end(), 0, 'heading');
  assert.deepStrictEqual(initial, marked.lexer(first));

  for (const delimiter of ['-', ':-', '|-|', '===', '# heading', '  - item']) {
    check(['One\n', 'Two', '\n', delimiter, '\n\nNext']);
  }
});

test('letter-led literal lines replace just the final text after a hard break', () => {
  const stream = createIncrementalLexer();
  const first = 'A **plan**  \nNext';
  let input = 'A **plan**  ';
  stream.write(input);
  const prior = stream.stats;
  const initial = stream.write('\nNext');
  const br = tokenAt(tokenAt(initial, 0, 'paragraph').tokens, 2, 'br');
  input = first;
  for (const chunk of [' ', '  \r', '\nThird \nFourth', '  \nThen  \nwww']) {
    input += chunk;
    const current = stream.write(chunk);
    assert.deepStrictEqual(current, marked.lexer(input));
    assert.equal(tokenAt(current, 0, 'paragraph').tokens[2], br);
    assert.equal(stream.stats.lexCalls, prior.lexCalls);
    assert.equal(stream.stats.inlineCalls, prior.inlineCalls);
  }
  for (const chunk of ['.example.org', ' and *more', '\nlines*', '\n---']) {
    input += chunk;
    assert.deepStrictEqual(stream.write(chunk), marked.lexer(input));
  }
  assert.deepStrictEqual(initial, marked.lexer(first));
  check(['First  \nSecond  \nThird', '  \nFourth', '\n', ':-', '\nRow']);
});
