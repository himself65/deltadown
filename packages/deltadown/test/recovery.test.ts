import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, marked } from 'marked';
import { test } from 'vitest';
import { tokenAt } from './tokens.js';

function replay(chunks: readonly string[]) {
  const s = createIncrementalLexer();
  const history = [];
  let input = '';
  for (const chunk of chunks) {
    input += chunk;
    const output = s.write(chunk);
    const expected = marked.lexer(input);
    history.push({ actual: output, expected });
    assert.deepStrictEqual(output, expected, JSON.stringify(input));
  }
  for (const { actual, expected } of history) assert.deepStrictEqual(actual, expected);
  return s;
}

test('ordinary unformatted runs can later become syntax', () => {
  for (const tail of ['.', 'x', '\n----', '\n\n[late]: /a', '@example.com', '\n-- | --', '\n']) {
    const s = replay(['First\n\n第二行\n\nwww', tail]);
    assert.ok(s.stats.paragraphs);
  }
  for (const text of [
    'one\n\n1. hi',
    'one\n\n    two',
    'one\n\n***',
    'one\n\n\t\n\nok',
    'one   \n\ntwo\n\n',
    'one\n\nwww.site.test',
    'one\n\n\nNext',
    'one\n\none and **two**',
  ]) {
    replay([text, '\n', '\nNext']);
  }
});

test('separate CR and LF writes retain normalized rows and raw update offsets', () => {
  const s = createIncrementalLexer();
  let raw = 'A | B\r\n--- | ---\r\n1 | 2\r';
  const old = s.update(raw);
  assert.deepStrictEqual(old, marked.lexer(raw));
  for (const next of ['\n', 'x | y\r', '\n3 | 4', '\r\n\r\nNext']) {
    raw += next;
    const current = s.update(raw);
    assert.deepStrictEqual(current, marked.lexer(raw));
    assert.equal(tokenAt(current, 0, 'table').rows[0], tokenAt(old, 0, 'table').rows[0]);
  }
  assert.equal(s.stats.full, 1);
  assert.equal(s.stats.fallback, 0);
  assert.deepStrictEqual(s.update(raw.replaceAll('\r\n', '\n')), marked.lexer(raw));
});

test('an edited end keeps the blocks before what proved that they ended', () => {
  const s = createIncrementalLexer();
  const head = '# Title\n\nFirst.\n\n- a\n- b\n\n';
  const old = s.update(`${head}Next \`\`\` fun`);
  for (const end of ['Next text', 'Nex', 'Next\n\n| a | b |\n| - | - |\n| 1']) {
    const current = s.update(head + end);
    assert.deepStrictEqual(current, marked.lexer(head + end));
    assert.equal(tokenAt(current, 0, 'heading'), tokenAt(old, 0, 'heading'));
    assert.equal(tokenAt(current, 4, 'list'), tokenAt(old, 4, 'list'));
  }
  assert.equal(s.stats.writes, 4);
});

test('an edited end undoes a cut that it proved', () => {
  const s = createIncrementalLexer();
  for (const text of [
    'Intro\nA | B\n--- | ---\n1 | 2\n\nEnd',
    'Intro\nA | B\n--- | -x-\n1 | 2\n\nEnd',
    'Intro\n# Title\ntext',
    'Intro\n#Title\ntext',
    '- a\n\nb',
    '- a\n\n  b',
    '- a\n\n- b',
    '> a\n\nb',
    '> a\nb',
    '[x]\n\n[x]: /one\n\nEnd',
    '[x]\n\n[x]: /two\n\nEnd',
    '[x]\n\n[x] /two\n\nEnd',
    '',
    'New',
  ])
    assert.deepStrictEqual(s.update(text), marked.lexer(text));
});

test('a committed reference dictionary resolves future cells until a new marker', () => {
  const s = replay([
    '[x]\n\n[x]',
    ': </one> "First"\n[y]: /two\n\nA | B\n--- | ---\n',
    '[x] | [y]\n',
    '[y] | [x]\n',
  ]);
  assert.equal(s.stats.fallback, 1);
  assert.equal(s.stats.tables, 2);
  const first = s.end();
  const next = s.write('\n[x]: /duplicate\n[z]: /new\n\n[x] and [z]');
  assert.equal(first.links.z, undefined);
  assert.equal(next.links.z?.href, '/new');
  assert.equal(next.links.x?.href, '/one');
  const paragraph = tokenAt(next, -1, 'paragraph');
  assert.equal(tokenAt(paragraph.tokens, 0, 'link').href, '/one');
  assert.equal(s.stats.fallback, 2);
});

test('uncommitted titles and labels may cross blank lines', () => {
  for (const [prefix, suffix] of [
    ['[x]: <a> "b>\n\nx', '"'],
    ['[x]: <a> (b>\n\nx', ')'],
    ['[x]: /a\n"open\n\nstill', ' a title"'],
    ['[x]: /a "one\\"\n\nmore', '"'],
    ['[x]: /a\n (title\n\nmore', ')'],
    ['[a\n\nb', ']: /new'],
    ['[r]\n\n> [r]: /one\n\nhello', ' [r]'],
    ['[a]: /a\n\nB\n\n[c]', ': /late'],
  ] as const)
    replay(['[x]\n\n', prefix, ...Array.from(suffix)]);
});

test('an actual blank line can close a quote while a list may continue', () => {
  replay(['> first\n\n1', '.', ' second', '\n\n2. next']);
  for (const space of ['\u00a0', '\ufeff', '\u3000', '\f', '\u2028']) {
    replay([`- x\n${space}\n\n- - -`, 'x']);
  }
});

test('inline HTML can carry link state, but block HTML can be sealed', () => {
  replay(['See <a href="link">here\n\n', 'www.example.org', '</a>\n\n', 'www.example.org']);
  replay([
    'A | B\n--- | ---\na | b\n',
    '<a href="/x">open | v\n',
    'www.test.org | x\n',
    '\nNext www.test.org',
  ]);
  const s = replay(['<pre>\n\ninside', '\n</pre>\n\n## Title\n\nText', ' and more']);
  assert.equal(s.stats.literals, 1);
});

test('rebind only dependent inline input under a new link dictionary', () => {
  const stream = createIncrementalLexer();
  const input = 'Plain text\n\n> See [map]\n\n- Details [map]\n- Other item\n\n[map]';
  const previous = stream.write(input);
  const prior = stream.stats;
  const written = ': /guide\n\nNext';
  const current = stream.write(written);
  assert.deepStrictEqual(previous, marked.lexer(input));
  assert.deepStrictEqual(current, marked.lexer(input + written));
  assert.equal(current[0], previous[0]);
  assert.notEqual(current[2], previous[2]);
  assert.equal(tokenAt(current, 4, 'list').items[1], tokenAt(previous, 4, 'list').items[1]);
  assert.equal(stream.stats.full, prior.full);
  assert.equal(stream.stats.inlineCalls - prior.inlineCalls, 2);
  assert.equal(stream.stats.rebindings, 1);
  const later = '\n\n[map]: /duplicate';
  const duplicate = stream.write(later);
  assert.deepStrictEqual(duplicate, marked.lexer(input + written + later));
  assert.equal(duplicate[2], current[2]);
  assert.equal(stream.stats.inlineCalls - prior.inlineCalls, 2);
});

test('a multiline label or task queue returns to full recovery', () => {
  for (const chunks of [
    ['Look [a b]\n\n[a\n\nb]', ': /guide'],
    ['- [x] [note]\n\n[note]', ': /note'],
  ]) {
    const stream = replay(chunks);
    assert.equal(stream.stats.rebindings, 0);
    assert.ok(stream.stats.full);
  }
});

test('an unrelated definition preserves bracket-bearing subtrees', () => {
  const stream = createIncrementalLexer();
  const text = 'Read [other]\n\n> Check [label]\n\n1. No [change]\n\n[x]';
  const before = stream.write(text);
  const after = stream.write(': /target');
  assert.deepStrictEqual(after, marked.lexer(`${text}: /target`));
  assert.deepStrictEqual(before, marked.lexer(text));
  for (const index of [0, 2, 4]) assert.equal(after[index], before[index]);
  assert.equal(stream.stats.rebindings, 1);
});

test('only a closed label before the opening fence rules out crossing references', () => {
  for (const prefix of ['[a](/url)\n\n', '[a]\n\nmore\n\n']) {
    const s = replay([prefix, '~~~ts\n', 'key]', ': value\n', 'next', '\n~~~\n\n', 'end']);
    assert.equal(s.stats.fallback, 0);
  }
  for (const prefix of ['[open', '[escaped\\]', '[a]\n\n[open', '[one\\[two\\]']) {
    const s = replay([prefix, '\r\n\r\n~~~ts\n', 'key]', ': /path']);
    assert.ok(s.stats.fallback);
    // A label does not cross a blank line, so the marker belongs to the code.
    assert.equal(s.end()[s.end().length - 1]?.type, 'code');
  }
  replay(['[old]: /url "title\n\n~~~ts\nkey]: /next\n', 'more', '\n"']);
});

test('inline images and raw tags allow independent later jobs, even after rebinding', () => {
  const first = '[<img alt="term">](/docs) and [x] <code>\n\nRead [x] & more\n\nNext';
  const stream = createIncrementalLexer();
  const prior = stream.write(first);
  const units = stream.stats.lexUnits;
  const snapshot = stream.write(' words');
  assert.equal(snapshot[0], prior[0]);
  assert.equal(stream.stats.lexUnits, units);
  const suffix = ' words\n\n[x]: /link';
  assert.deepStrictEqual(stream.write('\n\n[x]: /link'), marked.lexer(first + suffix));
  assert.deepStrictEqual(prior, marked.lexer(first));
  assert.equal(stream.stats.rebindings, 1);
  for (const tag of ['<a ', '<A ']) {
    for (const start of ['Look ', '## ', '> Go ', '- Item ', 'a | b\n---|---\nrow | ']) {
      replay([start + tag, 'href="/">here\n\nwww.', 'site.org', '</a> www.site.org']);
    }
  }
});

test('indented following definitions seal a title but an unfinished title must stay live', () => {
  for (const indent of [' ', '  ', '   ']) {
    const source = `[x]: /one\n${indent}[y]: /two\n\nSee [x]`;
    const stream = replay([source, ' and [y]', ' again']);
    assert.equal(stream.stats.fallback, 1);
    for (const [open, close] of [
      ['"', '"'],
      ["'", "'"],
      ['(', ')'],
    ] as const) {
      replay([`[x]: /one\n${indent}${open}title\n\nmore`, close, '\n\nSee [x]']);
    }
  }
});

test('only changed reference jobs in headers and rows are rebound', () => {
  const stream = createIncrementalLexer();
  const text = 'Name | [ID]\n--- | ---\none | [id]\ntwo | [other]\n\n[id]';
  const old = stream.write(text);
  const table = tokenAt(old, 0, 'table');
  const prior = stream.stats;
  const fresh = stream.write(': /url');
  assert.deepStrictEqual(fresh, marked.lexer(`${text}: /url`));
  assert.deepStrictEqual(old, marked.lexer(text));
  const next = tokenAt(fresh, 0, 'table');
  assert.notStrictEqual(next.header, table.header);
  assert.strictEqual(next.header[0], table.header[0]);
  assert.notStrictEqual(next.rows[0], table.rows[0]);
  assert.strictEqual(next.rows[0]?.[0], table.rows[0]?.[0]);
  assert.strictEqual(next.rows[1], table.rows[1]);
  assert.equal(stream.stats.inlineCalls - prior.inlineCalls, 2);
  assert.equal(stream.stats.full, prior.full);
  assert.equal(stream.stats.rebindings, 1);
});

test('definition lookups use the actual inline job and its normalization context', () => {
  for (const [start, def] of [
    ['[Straße]', '[STRASSE]: /u'],
    ['> See [a\n> b]', '[a b]: /u'],
    ['|[a\\|b]|X|\n|-|-|', '[a|b]: /u'],
    ['![[a\\]b]](/img)', '[a\\]b]: /u'],
    ['*a \\[b*]', '[b*]: /u'],
    ['|<a href="x">|[</a>][ref]|\n|-|-|\n|www.example.org|</a>|', '[ref]: /u'],
  ] as const) {
    replay([`${start}\n\nNext`, `\n\n${def}`, ' "title"', ' more']);
  }
});

test('type-6 HTML continues through end tags until a blank line is confirmed', () => {
  for (const opener of ['<div>', '  <TABLE ', '</p>', '<h6/>']) {
    const open = [opener, 'inside', '\n</div>', '\n', ' \t', 'body', '\r', '\n ', '\t'];
    const stream = replay(open);
    assert.equal(stream.stats.lexCalls, 1);
    const input = open.join('');
    assert.deepStrictEqual(stream.write('\n# Next'), marked.lexer(`${input}\n# Next`));
    tokenAt(stream.end(), -1, 'heading');
  }
  replay(['<div', 'ide> text']);
  replay(['<div\n', '\nNext']);
  replay(['<span>', ' text']);
  replay(['[label\n\n<div>', '\nline', ']', ': /url']);
});

test('a table and the first definition can share the write that establishes the cut', () => {
  const stream = createIncrementalLexer();
  const first = '|Name|Link|\n|-|-|\n|A|[x]|\n|B|[y]|\n\n[x]: ';
  const initial = stream.write(first);
  const old = tokenAt(initial, 0, 'table');
  const prior = stream.stats;
  let source = first;
  for (const chunk of ['/guide', ' "title', '"\n[y]', ': /next']) {
    source += chunk;
    const current = stream.write(chunk);
    assert.deepStrictEqual(current, marked.lexer(source));
    assert.equal(stream.stats.full, prior.full);
    const table = tokenAt(current, 0, 'table');
    assert.equal(table.header, old.header);
    if (!current.links.y) assert.equal(table.rows[1], old.rows[1]);
    assert.deepStrictEqual(initial, marked.lexer(first));
  }
  assert.equal(stream.stats.rebindings - prior.rebindings, 4);
  replay(['[x]: /u "start\n\n[y]: /v', ' end"', '\n\n[x] and [y]']);
  replay(['[open\n\ntext]: /u\n\n[x]:', ' /next', '\n\n[x]']);
});

test('a previously bound label survives a new table and a colliding definition', () => {
  const stream = createIncrementalLexer();
  let input = '[x]: /old "Original"\n\n|';
  stream.write(input);
  const next = ' [x] | [y] |\n|-|-|\n| [x] | cell |\n\n[X]: /later';
  input += next;
  const table = tokenAt(stream.write(next), 2, 'table');
  const before = stream.stats;
  const more = '2\n[y]: /new';
  const current = stream.write(more);
  assert.deepStrictEqual(current, marked.lexer(input + more));
  assert.equal(stream.stats.lexUnits - before.lexUnits, '[X]: /later'.length + more.length);
  assert.equal(current.links.x?.title, 'Original');
  assert.equal(current.links.y?.href, '/new');
  const updated = tokenAt(current, 2, 'table');
  assert.equal(updated.rows[0], table.rows[0]);
  assert.equal(updated.header[0], table.header[0]);
  assert.notEqual(updated.header[1], table.header[1]);
});

test('an isolated table header must not become a standalone definition', () => {
  for (const indent of ['', ' ', '  ', '   ']) {
    replay([`x\n${indent}[\n-|\n`, ']:>', '\n\nmore']);
  }
});

test('removing text can finish an HTML closing tag across a blank line', () => {
  const reader = createIncrementalLexer();
  for (const source of ['</x\n\n>b', '</x\n\n>', '</x\n\n>continued']) {
    assert.deepStrictEqual(reader.update(source), marked.lexer(source));
  }
});

test('failed edits hide the provisional prefix and retry only the new input', () => {
  const s = createIncrementalLexer();
  const head = '# Heading\n\n| h |\n| - |\n| ';
  const old = s.update(`${head}before`);
  const next = `${head}after\r`;
  const { lex } = Lexer.prototype;
  const error = new RangeError('failed edit');
  try {
    Lexer.prototype.lex = () => {
      throw error;
    };
    assert.throws(
      () => s.update(next),
      (thrown) => thrown === error,
    );
  } finally {
    Lexer.prototype.lex = lex;
  }
  assert.equal(s.stats.writes, 2);
  assert.deepStrictEqual(s.end(), marked.lexer(''));
  assert.deepStrictEqual(s.write('\n| last'), marked.lexer(`${next}\n| last`));
  assert.deepStrictEqual(old, marked.lexer(`${head}before`));
});

test('a placeholder gives way to the block it stood for', () => {
  const head = '# Title\n\n- a\n- b\n\n';
  for (const end of ['```js\ncode\n```\n\nNext', '| a |\n| - |\n| 1 |', '> a\nb']) {
    const s = createIncrementalLexer();
    const old = s.update(`${head}…`);
    const current = s.update(head + end);
    assert.deepStrictEqual(current, marked.lexer(head + end));
    assert.equal(tokenAt(current, 0, 'heading'), tokenAt(old, 0, 'heading'));
    assert.equal(tokenAt(current, 2, 'list'), tokenAt(old, 2, 'list'));
  }
});
