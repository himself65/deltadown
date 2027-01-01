import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { Marked, type MarkedExtension, marked, Renderer, type Tokens } from 'marked';
import { test, vi } from 'vitest';
import { tokenAt } from './tokens.js';

const header = '| Name | **Value** |\n| :--- | ---: |\n';

function replay(chunks: readonly string[]) {
  const stream = createIncrementalLexer();
  const parser = new Marked(stream.extension);
  let source = '';
  const history = chunks.map((chunk) => {
    source += chunk;
    const html = marked.parse(source);
    assert.equal(parser.parse(source), html, JSON.stringify(source));
    const actual = stream.end();
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, JSON.stringify(source));
    return { actual, expected, html };
  });
  const stats = stream.stats;
  stream.reset();
  for (const { actual, expected, html } of history) {
    assert.deepStrictEqual(actual, expected);
    assert.equal(new Marked().parser(actual), html);
  }
  return { stats, snapshots: history.map(({ actual }) => actual) };
}

test('only newly completed strong spans need rendering after an append', () => {
  const table = `# **Heading**\n\n${header}a | **one**\nb | **two**\nc | **thr`;
  for (const [before, after] of [
    [table, `${table}ee**`],
    ['Read **one** and **two** ', 'Read **one** and **two** **three** '],
  ] as const) {
    const parser = new Marked(createIncrementalLexer().extension);
    const expected = marked.parse(after);
    assert.equal(parser.parse(before), marked.parse(before));
    // Observe the stock renderer without installing a custom renderer,
    // which would opt this parse out of the cache.
    const strong = vi.spyOn(Renderer.prototype, 'strong');
    try {
      assert.equal(parser.parse(after), expected);
      assert.deepStrictEqual(
        strong.mock.calls.map(([token]) => token.text),
        ['three'],
      );
    } finally {
      strong.mockRestore();
    }
  }
});

test('renders an empty table, settled rows and a changing last row through interruption', () => {
  const { snapshots, stats } = replay([
    header,
    '| a | one |\n| b | two |\n',
    '| c | **thr',
    'ee** |',
    '\r',
    '\n| d \\',
    '| e | `four` |\n',
    '#',
    ' After\n\nDone',
  ]);
  assert.ok(stats.tables > 0);
  const tables = snapshots.map((snapshot) => tokenAt(snapshot, 0, 'table'));
  const partial = tables[2];
  const changed = tables[3];
  const final = tables.at(-1);
  assert.ok(partial && changed && final);
  assert.equal(partial.header, final.header);
  assert.equal(partial.rows[0], final.rows[0]);
  assert.notEqual(partial.rows[2], changed.rows[2]);
  assert.equal(changed.rows[2], final.rows[2]);
});

test('renders growing inline spans up to a change of block type', () => {
  const { snapshots, stats } = replay([
    'Read **this** ',
    ...'and *that*, ~~gone~~ `<&>` [link](/a_(b) "T") ![猫](pic) &amp; 🐈'.split(''),
    '\n',
    '===',
    '\n\n> quote **more**\n\n- [x] first',
    '\n\n- [ ] second\n\nNext',
    ' paragraph.',
  ]);
  const first = snapshots[0];
  const next = snapshots[1];
  assert.ok(first && next && stats.inlineCalls > 0);
  assert.equal(tokenAt(first, 0, 'paragraph').tokens[1], tokenAt(next, 0, 'paragraph').tokens[1]);
});

test('late definitions invalidate cached headings, lists, quotes, paragraphs and cells', () => {
  const { stats } = replay([
    '# [x]\n\n> [x]\n\n- [x][x]\n\nSee **here** [x]\n\n',
    header.replace('Name', '[x]'),
    'a | [x]\nb | [x]\n',
    'c | [x]\n\n[x]',
    ': /one',
    '-more',
    ' "Title"',
    '\n\nAgain [x]',
  ]);
  assert.ok(stats.tables > 0 && stats.fallback > 0);
});

test('partial HTML tags can change literal text, escaping and automatic links', () => {
  for (const tag of ['script', 'pre', 'style', 'textarea']) {
    const source = `<${tag}>\n**x** & <y>\n\n</${tag.toUpperCase()}>\n\n# **Next**`;
    const { stats } = replay(source.split(''));
    assert.ok(stats.literals > 0);
  }
  replay([
    'Start **here** ',
    ...'<b> yes </b> <a href="/x">www.example.org</a> <code>&</code> www.example.org'.split(''),
  ]);
});

test('repeating, truncating, replacing and resetting a source never replays stale HTML', () => {
  const stream = createIncrementalLexer();
  const parser = new Marked(stream.extension);
  const original = `${header}a | [x]\nb | old\n\n[x]: /old`;
  assert.equal(parser.parse(original), marked.parse(original));
  const first = stream.end();
  const stats = stream.stats;
  assert.equal(parser.parse(original), marked.parse(original));
  assert.equal(stream.end(), first);
  assert.deepStrictEqual(stream.stats, stats);
  for (const input of [header, `${header}a | [x]\nb | new`, 'Plain **x** ', '', original]) {
    assert.equal(parser.parse(input), marked.parse(input));
    assert.deepStrictEqual(stream.end(), marked.lexer(input));
  }
  stream.reset();
  assert.deepStrictEqual(stream.end(), marked.lexer(''));
  assert.equal(parser.parse('[x]'), marked.parse('[x]'));
  assert.deepStrictEqual(stream.end(), marked.lexer('[x]'));
  assert.deepStrictEqual(first, marked.lexer(original));
});

test('a per-call renderer can override a warm cache without affecting the next call', () => {
  class Custom extends Renderer {
    override strong(token: Tokens.Strong) {
      return `<custom>${token.text}</custom>`;
    }
  }
  const stream = createIncrementalLexer();
  const parser = new Marked(stream.extension);
  const source = `# **Heading**\n\n${header}x | **one**\ny | **two**\n`;
  assert.equal(parser.parse(source), marked.parse(source));
  const previous = stream.end();
  const next = `${source}z | **three**`;
  assert.equal(
    parser.parse(next, { renderer: new Custom() }),
    marked.parse(next, { renderer: new Custom() }),
  );
  assert.equal(stream.end(), previous);
  assert.equal(parser.parse(next), marked.parse(next));
  assert.deepStrictEqual(stream.end(), marked.lexer(next));
  assert.deepStrictEqual(previous, marked.lexer(source));
});

for (const order of ['before', 'after']) {
  test(`custom renderers and token hooks installed ${order} the stream keep stock behavior`, () => {
    const extras: MarkedExtension[] = [
      { renderer: { strong: ({ text }) => `<custom>${text}</custom>` } },
      {
        hooks: {
          processAllTokens(tokens) {
            tokens.shift();
            return tokens;
          },
        },
      },
    ];
    for (const extra of extras) {
      const stream = createIncrementalLexer();
      const parser =
        order === 'before'
          ? new Marked(extra, stream.extension)
          : new Marked(stream.extension, extra);
      const stock = new Marked(extra);
      for (const source of ['# **a**', '# **a**\n\n**b**', `${header}a | **b**`]) {
        assert.equal(parser.parse(source), stock.parse(source));
      }
      assert.equal(stream.stats.writes, 0);
    }
  });

  test(`a postprocessor installed ${order} the stream cannot change later renderers`, () => {
    const extra: MarkedExtension = {
      hooks: {
        postprocess(html) {
          // Stock Marked gives this hook the current call's renderer.
          assert.ok(this.options.renderer);
          this.options.renderer.strong = () => '<custom/>';
          return `<article>${html}</article>`;
        },
      },
    };
    const stream = createIncrementalLexer();
    const parser =
      order === 'before'
        ? new Marked(extra, stream.extension)
        : new Marked(stream.extension, extra);
    const stock = new Marked(extra);
    for (const source of ['A **one** ', 'A **one** **two** ', header]) {
      assert.equal(parser.parse(source), stock.parse(source));
    }
  });
}

test('async rendering keeps concurrent streams and their link dictionaries separate', async () => {
  async function render(destination: string) {
    const stream = createIncrementalLexer();
    const parser = new Marked(stream.extension);
    let source = '';
    for (const chunk of ['A **word** ', '[x]\n\n', header, 'a | [x]\n', `\n[x]: ${destination}`]) {
      source += chunk;
      assert.equal(await parser.parse(source, { async: true }), marked.parse(source));
      assert.deepStrictEqual(stream.end(), marked.lexer(source));
    }
    assert.equal(stream.end().links.x?.href, destination);
  }
  await Promise.all([render('/left'), render('/right')]);
});

test('escapes exactly the open code delta and keeps language and trailing LFs', () => {
  for (const fence of ['~~~', '```']) {
    const { stats } = replay([
      `${fence}js" <test>\n`,
      'a&',
      'amp;',
      '<tag>\r',
      '\n',
      '\n',
      '"',
      "'",
      '\n\n',
      '🌘',
      '\n',
      fence,
      '\n\nEnd',
    ]);
    assert.ok(stats.literals >= 6);
  }
});

test('an interrupted table with fewer rows does not duplicate the new last row', () => {
  const parser = new Marked(createIncrementalLexer().extension);
  const input = `${header}a | one\nb | two\n#`;
  assert.equal(parser.parse(input), marked.parse(input));
  assert.equal(parser.parse(`${input} Heading`), marked.parse(`${input} Heading`));
});

test('literal updates preserve completed siblings and carry the exact trailing spaces', () => {
  const start = '1. Already **done**\n2. Next\n   - Earlier\n   - A';
  const chunks = [' ', ' ', 'new', ' item ', 'grows', '   ', 'today'];
  const { snapshots, stats } = replay([start, ...chunks]);
  assert.equal(stats.lexCalls, 1);
  assert.equal(stats.literals, chunks.length);
  const lists = snapshots.map((snapshot) => tokenAt(snapshot, 0, 'list'));
  const first = lists[0];
  const nested = (list: Tokens.List) => tokenAt(list.items[1]?.tokens ?? [], -1, 'list');
  assert.ok(first);
  for (const list of lists.slice(1)) {
    assert.equal(list.items[0], first.items[0]);
    assert.equal(nested(list).items[0], nested(first).items[0]);
  }
  const parser = new Marked(createIncrementalLexer().extension);
  const after = start + chunks.join('');
  const expected = marked.parse(after);
  void parser.parse(start);
  const strong = vi.spyOn(Renderer.prototype, 'strong');
  try {
    assert.equal(parser.parse(after), expected);
    assert.equal(strong.mock.calls.length, 0);
  } finally {
    strong.mockRestore();
  }
});

test('rechecks the list for a URL split across writes, blank lines and late definitions', () => {
  const { stats } = replay([
    '- A',
    ' w',
    'ww',
    '.example.com',
    '\n- Next',
    '  ',
    '\n\n- [x] Done',
    '\n- [ref]',
    '\n\n[ref]: /a',
  ]);
  assert.ok(stats.literals >= 2);
  assert.ok(stats.lexCalls > 1);
  assert.ok(stats.fallback);
});

test('a confirmed sibling fences off a tight prefix until a blank line makes it loose', () => {
  const first = '7. **stable**\n8. Grow';
  const at = first.indexOf('8.');
  const next = ' **bold**\n9. ';
  const { snapshots, stats } = replay([first, next]);
  assert.equal(stats.lexUnits, first.length + first.length - at + next.length);
  const [previous, after] = snapshots;
  assert.ok(previous && after);
  const initial = tokenAt(previous, 0, 'list');
  const current = tokenAt(after, 0, 'list');
  assert.equal(current.start, 7);
  assert.equal(initial.items[0], current.items[0]);
  const { snapshots: changed } = replay([first, next, 'Third', '\n\n10. Loose']);
  const final = changed.at(-1);
  assert.ok(final);
  assert.equal(tokenAt(final, 0, 'list').loose, true);
});

test('retains the exact source across undecided markers and list interruptions', () => {
  for (const chunks of [
    ['- a\n- b\n-', '--', '\n\nAfter'],
    ['- a\n- b', ' ', '\n', '  - c', '\n  - d', '  ', '\n\n  more'],
    ['1) one\n2) two', '\n3', ') three', '\n\n4) four'],
    ['- a\n- b', '  ', '**bold**', '\n# next\n\n[x]', '\n\n[x]: /late'],
    ['- a\n- b', '\n\n> q', '\n\n- next'],
    ['- [ ] a\n- b', '  ', '\n- [x] c', '\n\n- d'],
    ['- <a>\n- b', ' www.', 'example.com', '</a>'],
  ])
    replay(chunks);
});

test('short runs inside a code fence remain incremental until a possible closer arrives', () => {
  for (const marker of ['~', '`']) {
    const fence = marker.repeat(4);
    const { stats } = replay([
      `${fence}ts\r\n`,
      'const body = ',
      marker,
      'a < b && b > c',
      marker,
      ';\r',
      `\n  ${marker}`,
      marker,
      marker,
      '\n',
      'end\n',
    ]);
    assert.equal(stats.lexCalls, 0);
    assert.equal(stats.literals, 10);
    for (const suffix of [fence, `  ${fence}~\`  `, `${fence}\t`, `${fence}x`, `${fence}\u2028`]) {
      replay([`${fence}lang\n`, 'first\n', ...suffix.split(''), '\n\nnext']);
    }
    replay([`${fence}\nline\n${fence}\n`, 'next']);
    replay([`${fence}\nline\n${fence}`, ' reopens\n', 'next', `\n${fence}`]);
  }
  replay(['[label\n\n~~~\n', 'some text]', ': /url']);
});

test('ordinary colons and formatted cells can become autolinks and references on later writes', () => {
  const { stats } = replay([header, '10:45 | **one**\n', '[train](/line/2) | *two*\n']);
  assert.equal(stats.inlineCalls, 0);
  assert.equal(stats.tables, 2);
  for (const url of [
    'https://example.org',
    'ftp://example.org',
    'mailto:user@example.org',
    'xmpp:name@example.org',
  ]) {
    replay([header, 'first | ', ...url.split(''), '\n\nnext']);
  }
  replay(['[x]: /first\n\n', header, 'see | earlier [x]', '\n', 'later | [x]', '(/next)']);
  replay([header, 'name | use [x]', '\n', '\n[x]: /next']);
});

test('formatted list jobs exclude task, HTML and link contexts', () => {
  const { stats } = replay([
    '1. Inspect **today**.\n   - *one*\n   - east',
    'bound\n2. More ~~notes~~\n',
    '   - [x] Read **this**\n   - [ ] [guide](/local)',
    '\n\n> <a href="/">open\n>\n> www.example.org\n>\n> </a>',
  ]);
  assert.ok(stats.spanJobs >= 2);
});

test('index signatures stay local in open fences with no possible earlier label', () => {
  const row = 'type Row = { [key: string]: number };\n';
  for (const prefix of ['', '## Types\r\n\r\n', '🛤 Map\n\n', 'See [docs](/api)\n\n']) {
    const header = `${prefix}~~~ts\n`;
    for (const start of [header, header + row]) {
      const { stats } = replay([start, '[x]', ': value\n', row, row]);
      const delegated = prefix.startsWith('🛤');
      assert.equal(stats.lexCalls, Number(delegated));
      assert.equal(stats.literals, 4);
      replay([start, row, '~~~\n\n[ref]: /last', '\n\nSee [ref]']);
    }
  }
  const { stats } = replay(['[crossing\r', '\n\r\n~~~ts\n', 'x]', ': /page']);
  assert.ok(stats.fallback > 0);
});

test('simple opening and closing lines skip block lexing and keep the exact code raw', () => {
  for (const fence of ['~~~', '```', '````']) {
    for (const [first, rest] of [
      ['', ''],
      ['x\n', ''],
      ['\n', '\n'],
      ['x', ' & <y>\n'],
      ['x\n', 'y\n\n'],
      ['x\r', '\n'],
    ] as const) {
      const opener = `## Example\n\n${fence} jsx \t\r\n`;
      const { stats, snapshots } = replay([
        opener + first,
        `${rest}${fence}\n\nNext`,
        ' sentence.',
      ]);
      assert.equal(stats.lexCalls, 0);
      assert.equal(snapshots[0]?.[0], snapshots[2]?.[0]);
      assert.equal(snapshots[1]?.[2], snapshots[2]?.[2]);
    }
  }
});

test('ambiguous opening lines, marker runs and gaps return to the full block grammar', () => {
  for (const first of ['  ~~~py', '~~~a\\+b', '~~~`info', '```a`b', '```js\nx\n```']) {
    const { stats } = replay([`${first}\n`, 'body', '\n~~~\n\nEnd']);
    assert.ok(stats.lexCalls > 0, first);
  }
  for (const tail of [
    '~~~\n\nX',
    '\n ~~~\n\nX',
    '\n~~~`\n\nX',
    '\n~~~\n\n X',
    '\n~~~\n\n\n',
    '\n~~~X\n~~~\n\nEnd',
  ]) {
    const { stats } = replay(['~~~js\nx', tail, 'y']);
    assert.ok(stats.lexCalls > 0, tail);
  }
  replay(['~~~\nx\n~~', '~\n\nEnd']);
  replay(['[a\n\n~~~\nx', '\n~~~\n\nEnd', ']: /dest']);
  replay(['[ref]: /url\n\n~~~\nx', '\n~~~\n\nSee [ref]']);
});

test('tight checkbox lists keep exact separators until a loose or nested item arrives', () => {
  for (const bullet of ['-', '+', '*']) {
    const tasks = [
      `# Tasks\n\n${bullet} [x] First`,
      '\r',
      `\n${bullet} [X] 完成\n${bullet} [ ] Pending`,
    ];
    const { stats } = replay([...tasks, '\n\nSee **notes**']);
    assert.equal(stats.lexCalls, 0);
    for (const rest of [
      `\n\n${bullet} [x] Loose`,
      '\n  - Child',
      '\n    next',
      '\n\n[ref]: /notes',
      '\n\n> Other',
      '  \nnext',
      ' www.example.org',
      '\n\nTitle\n---',
    ])
      replay([...tasks, rest, '\n\nend']);
  }
  for (const text of [
    '* [x] x\n- [ ] y',
    '- [x] a\n- b',
    '+ [ ]  spaced',
    '- [x] <a>',
    '- [ ] [a](/b)',
  ]) {
    assert.ok(replay([text]).stats.lexCalls > 0, text);
  }
});

test.each([
  '- [x] 确认 **设备**\r\n- [ ] Check *price',
  '- [x] **Week 1:** Plan\n- [ ] **第 2 周*',
  '- [x] Read notes\n- [ ] `Review` fees\n- [ ] *Check',
])('formatted tasks keep completed items until the list shape changes (%#)', (tasks) => {
  const { snapshots } = replay([
    tasks,
    '*',
    '\n-',
    ' [',
    'X',
    '] ',
    'Read `code`',
    '\n\n- [x] End',
  ]);
  const lists = snapshots.map((tokens) => tokenAt(tokens, 0, 'list'));
  const first = lists[0]?.items[0];
  for (const list of lists.slice(1, -1)) assert.equal(list.items[0], first);
  assert.equal(lists.at(-1)?.loose, true);
  assert.notEqual(lists.at(-1)?.items[0], first);
  for (const next of [
    '\n  -',
    '\n- [x] See [ref]\n\n[ref]: /url',
    '\n- [x] See <a>',
    '\n- plain',
    '\n+ [ ] Mixed',
    '\n  - [ ] Nested',
    '\n\n# Next',
  ])
    replay([tasks, '*', next, ' end']);
});

test('only the last task can gain a separator when a sibling arrives', () => {
  const { snapshots } = replay([
    '## Heading\n\n- [X] First\n- [ ] Second',
    ' part\n- [ ] Third',
    '\n- [x] Fourth\n',
    '\n- [ ] Loose',
  ]);
  const lists = snapshots.map((tokens) => tokenAt(tokens, 2, 'list'));
  assert.equal(lists[0]?.items[0], lists[1]?.items[0]);
  assert.notEqual(lists[0]?.items[1], lists[1]?.items[1]);
  assert.equal(lists[1]?.items[1], lists[2]?.items[1]);
  assert.notEqual(lists[2]?.items[0], lists[3]?.items[0]);
  assert.equal(lists[3]?.loose, true);
});

test('a short run before a non-marker cannot interfere with an exact closer', () => {
  for (const marker of ['~', '`']) {
    const fence = marker.repeat(3);
    const { stats } = replay([`${fence}lang\nlast ${marker}${marker}`, `x\n${fence}\n\nAfter`]);
    assert.equal(stats.lexCalls, 0);
    replay([`${fence}\nbody\n${marker}${marker}`, `${marker}\n\nAfter\n${fence}\n\nEnd`]);
  }
});

test('a split checkbox keeps the confirmed prefix until the list becomes loose', () => {
  const { snapshots, stats } = replay([
    '- [x] One\n- [ ] Two',
    '\n-',
    ' ',
    '[',
    'x',
    ']',
    ' ',
    'Three ',
    'parts',
    '\n\n- [x] Loose',
  ]);
  const first = tokenAt(snapshots[0] ?? [], 0, 'list').items[0];
  for (const snapshot of snapshots.slice(1, -1))
    assert.equal(tokenAt(snapshot, 0, 'list').items[0], first);
  assert.notEqual(tokenAt(snapshots.at(-1) ?? [], 0, 'list').items[0], first);
  assert.equal(stats.full, 0);
});

test('blank lines promote previous tasks without changing earlier snapshots', () => {
  const { snapshots, stats } = replay([
    '- [x] One\n- [ ] Two',
    '\r\n\r',
    '\n- [X] Three',
    '\n- [ ] Four',
    '\n\n- [x] Five',
    '\n\nFinal',
  ]);
  const lists = snapshots.map((tokens) => tokenAt(tokens, 0, 'list'));
  assert.deepStrictEqual(
    lists.map((item) => item.loose),
    [false, false, true, true, true, true],
  );
  assert.notEqual(lists[0]?.items[0], lists[2]?.items[0]);
  assert.equal(lists[2]?.items[0], lists[5]?.items[0]);
  assert.equal(lists[2]?.items[1], lists[5]?.items[1]);
  assert.equal(stats.lexCalls, 0);
});

test('a provisional gap may turn into a rule, continuation or nested item', () => {
  for (const tail of ['-', ' [ ] Item', '-\nmore', ' [x] <a>', '  [ ]  spaced']) {
    replay(['- [x] A\n- [ ] B\n\n-', tail, '-', '\n\nAfter']);
  }
  replay(['- [x] A\n\n- [x] B\n- [x] C', '\n-', ' [x] D', '\n\n  - nested']);
});

test('a possible Setext heading in a child leaves the checkbox of its task alone', () => {
  const base = '- [x] First\n  - Child\n- [ ] Second\n  - Read **notes**.';
  const { snapshots } = replay([
    base,
    '\n- [x] Third',
    '\n  -',
    ' Child',
    '\n- [ ] End',
    '\n\n- [x] Loose',
  ]);
  const lists = snapshots.map((v) => tokenAt(v, 0, 'list'));
  assert.equal(lists[0]?.items[0], lists[1]?.items[0]);
  assert.deepStrictEqual(lists[1]?.items[0], lists[2]?.items[0]);
  assert.deepStrictEqual(lists[1]?.items[0], lists[3]?.items[0]);
  assert.equal(lists[3]?.items[0], lists[4]?.items[0]);
  assert.equal(lists[5]?.loose, true);
  for (const tail of [
    '\n  - [x] Child',
    '\n  - <a>open',
    '\n- [ ] [ ] More',
    '\n\n  child',
    '\n  ---',
    '\n  - nested [k]\n\n[k]: /late',
  ])
    replay([base, '\n- [x] Third', ...tail.split('')]);
});

test('an exact closer can wait for a gap across writes or reopen as body text', () => {
  for (const marker of ['~~~', '```', '~~~~']) {
    const initial = `${marker}ts\nline\n`;
    for (const gap of ['', '\n', '\n\n']) {
      const remaining = '\n\n'.slice(gap.length);
      const { stats } = replay([initial, marker + gap, ...Array.from(remaining), 'Next paragraph']);
      assert.equal(stats.lexCalls, 0);
      replay([initial, marker + gap, ' reopen\n', marker, '\n\n[x]: /x']);
      replay([initial, marker + gap, ' \n\n', 'Next']);
      replay([initial, marker + gap, '\n\n\n', 'Next']);
    }
    replay([initial, marker, '\r', '\n\r', '\nNext']);
    replay(['[long\n\n', initial, marker, '\n\nend]: /dest']);
    const stream = createIncrementalLexer();
    stream.write(initial);
    stream.write(marker);
    stream.reset();
    assert.deepStrictEqual(stream.write('\n\nNext'), marked.lexer('\n\nNext'));
  }
});

test('a closed strong label can keep its inline prefix until the block changes', () => {
  for (const label of ['**Note:**', '**注意：**', '**Plan 2**']) {
    const { stats, snapshots } = replay([`${label} `, 'more **text** ', 'now', '\n\n# Title']);
    assert.equal(stats.lexCalls, 0);
    assert.equal(stats.inlineCalls, 0);
    const labels = snapshots.map((tokens) => tokenAt(tokens, 0, 'paragraph').tokens[0]);
    assert.equal(labels[0]?.type, 'strong');
    for (const strong of labels) assert.equal(strong, labels[0]);
    replay([label, ' body', '\n', '===']);
    replay([label, ' [a]', '\n\n[a]', ': /doc']);
    replay([label, ' <a href="url">', 'www.example.com', '</a>']);
  }
  for (const ambiguous of ['**word**x', '**word*** ', '**a_b** ', '**[a]** ', '**mid *b*** '])
    replay([ambiguous, '*next* ', '\n---']);
});
