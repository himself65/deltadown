import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension, isPendingTag, isTag } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';
import { test } from 'vitest';
import { tokenAt } from './tokens.ts';

const settings = {
  tags: { stock: {}, reference: { attributes: ['url', 'title'] } },
  singleTilde: false,
  cjkEmphasis: true,
  cjkUrlBoundary: true,
};
const reader = new Marked(createMarkdownExtension(settings));

function replay(doc: string) {
  const stream = createIncrementalLexer(settings);
  const renderer = new Marked(createIncrementalLexer(settings).extension);
  const history: [TokensList, TokensList][] = [];
  for (let i = 1; i <= doc.length; i++) {
    const prefix = doc.slice(0, i);
    const tokens = stream.write(doc.charAt(i - 1));
    const full = reader.lexer(prefix);
    assert.deepStrictEqual(tokens, full, prefix);
    assert.equal(renderer.parse(prefix), reader.parse(prefix), prefix);
    history.push([tokens, full]);
  }
  for (const edit of [doc.slice(2), doc, doc.replaceAll('stock', 'reference'), ''])
    assert.deepStrictEqual(stream.update(edit), reader.lexer(edit));
  for (const [previous, expected] of history) assert.deepStrictEqual(previous, expected);
}

test('literal content cannot close surrounding formatting, steal a link or extend a URL', () => {
  for (const marker of ['*', '**', '~~']) {
    const src = `${marker}甲 <reference url="u">a${marker} b</reference> 乙${marker}`;
    const spans = tokenAt(reader.lexer(src), 0, 'paragraph').tokens;
    const outer = tokenAt(spans, 0, marker === '~~' ? 'del' : marker === '**' ? 'strong' : 'em');
    assert.equal(outer.raw, src);
    assert.deepStrictEqual(
      outer.tokens.filter(isTag).map((t) => t.text),
      [`a${marker} b`],
    );
    replay(src);
  }
  for (const [src, types] of [
    ['[甲 <reference>b](c)</reference> 乙', ['text', 'tag', 'text']],
    ['[甲 <reference>b](c)</reference> 乙](u)', ['link']],
    ['https://example.org<stock>X</stock> text', ['link', 'tag', 'text']],
    ['<mi-0> <stock>literal <mi-x1></stock>', ['html', 'text', 'tag']],
  ] as const) {
    assert.deepStrictEqual(
      tokenAt(reader.lexer(src), 0, 'paragraph').tokens.map((t) => t.type),
      types,
    );
    replay(src);
  }
});

test('configured names keep standalone lines in the paragraph and a later opener wins', () => {
  const open = '<reference url="a">';
  const close = '</reference>';
  for (const [src, expected] of [
    [`${open}\n标题\n${close}\n后文 **粗**`, ['tag', 'text', 'strong']],
    [`${close}\n后文 **粗**`, ['html', 'text', 'strong']],
    [`${open}甲 <REFERENCE url="b">乙${close}`, ['html', 'text', 'tag']],
  ] as const) {
    const spans = tokenAt(reader.lexer(src), 0, 'paragraph').tokens;
    assert.deepStrictEqual(
      spans.map((t) => t.type),
      expected,
    );
    replay(src.replaceAll('\n', '\r\n'));
  }
});

test('incomplete opener is a separate text span and never an autolink', () => {
  for (const raw of [
    '<refe',
    '<REFERENCE',
    '<reference url="https://example.org',
    '<reference title="a>b',
  ]) {
    const src = `甲 ${raw}`;
    const spans = tokenAt(reader.lexer(src), 0, 'paragraph').tokens;
    assert.equal(spans.length, 2);
    const last = spans[1];
    assert.ok(last && isPendingTag(last));
    assert.deepStrictEqual(last, { type: 'text', pending: true, text: raw, raw });
    replay(src);
  }
  replay('甲 <reference title="a>b">Title</referencX</REFERENCE >.');
});

test('only the final writable leaf can keep unfinished markup', () => {
  for (const partial of ['<refe', '<stock>ABC</stO']) {
    for (const before of [
      '甲 ',
      '- 甲 ',
      '> 甲 ',
      '# 甲 ',
      'a|b\n-|-\na|',
      '> a|b\n> -|-\n> a|',
      '- a|b\n  -|-\n  a|',
    ]) {
      const src = before + partial;
      const ongoing = (input: string) => {
        const found: string[] = [];
        void reader.walkTokens(reader.lexer(input), (t) => {
          if (isTag(t) && !t.done) found.push(t.text);
          if (isPendingTag(t)) found.push(t.raw);
        });
        return found;
      };
      const expected = [partial === '<refe' ? partial : 'ABC'];
      assert.deepStrictEqual(ongoing(src), expected, src);
      assert.deepStrictEqual(
        ongoing(`${src}\n`),
        before.includes('|') || before.startsWith('#') ? [] : expected,
        src,
      );
      replay(`${src}\n\nnext`);
    }
    for (const tail of ['\n- item', '\n> quote', '\n# heading', '\n\nnext']) {
      const src = `A ${partial} **bold**${tail}`;
      assert.deepStrictEqual(reader.lexer(src), marked.lexer(src));
      replay(src);
    }
  }
  for (const row of ['<stock>X | next', 'first | <stock>X |', '<stock>x|y</stock> | <stock>X |']) {
    replay(`a|b\n-|-\n${row}\n`);
  }
  replay('[q] <reference>**unfinished**\n\n[q]: /late');
});

test('a placeholder cannot claim a real definition or alter its destination', () => {
  for (const [src, href] of [
    ['[Q]: miq0 "<miq0>"\n\n[<stock>](a)</stock>][Q]', 'miq0'],
    ['[Q]: miq0 "<miq0>"\n\n[![x](u) <stock>X</stock>][Q]', 'miq0'],
    ['[<miq0>]: /bad\n\n[<stock>A</stock>]', undefined],
    ['[<stock>A</stock>]: /ok\n\n[<stock>A</stock>]', '/ok'],
    ['[<stock>A</stock>]\n\n[<stock>A</stock>]: /late', '/late'],
  ] as const) {
    const doc = reader.lexer(src);
    const block = doc.find((t) => t.type === 'paragraph');
    assert.ok(block && 'tokens' in block && block.tokens);
    const first = block.tokens[0];
    if (href === undefined) assert.equal(first?.type, 'text');
    else {
      const link = tokenAt(block.tokens, 0, 'link');
      assert.equal(link.href, href);
      if (href === 'miq0') assert.equal(link.title, '<miq0>');
    }
    replay(src);
  }
});

test('quoted blank lines end the writable paragraph even without a trailing LF', () => {
  for (const raw of ['<stock>X', '<refe']) {
    for (const suffix of ['\n>\n', '\n>\n>', '\n> \n']) {
      const src = `> A ${raw}${suffix}`;
      assert.deepStrictEqual(reader.lexer(src), marked.lexer(src));
      replay(src);
    }
  }
});

test('invalid openers stay literal and punctuation escapes never turn into marker keys', () => {
  const raw = '<stock>a <stock /bad> b</stock>';
  const doc = reader.lexer(`[${raw}](mi\\-0 "<mi\\-0>")`);
  const link = tokenAt(tokenAt(doc, 0, 'paragraph').tokens, 0, 'link');
  assert.equal(link.href, 'mi-0');
  assert.equal(link.title, '<mi-0>');
  assert.deepStrictEqual(
    link.tokens.filter(isTag).map((t) => t.text),
    ['a <stock /bad> b'],
  );
  replay(raw);
});

test('pending requires a possible completion and label comparison uses the Marked case fold', () => {
  for (const raw of ['<stock /bad', '<reference =', '<stock/invalid']) {
    assert.deepStrictEqual(reader.lexer(raw), marked.lexer(raw));
    replay(raw);
  }
  const src = '[<mıq0>]: /x\n\n[<mıq0>] <stock>A</stock>';
  const paragraph = tokenAt(reader.lexer(src), -1, 'paragraph');
  assert.equal(tokenAt(paragraph.tokens, 0, 'link').href, '/x');
  replay(src);
  const custom = new Marked(createMarkdownExtension({ tags: { tool_result: {} } }));
  const tokens = tokenAt(custom.lexer('</tool_result>\n后文 **粗**'), 0, 'paragraph').tokens;
  assert.deepStrictEqual(
    tokens.map((t) => t.type),
    ['html', 'text', 'strong'],
  );
});

test('a close in the later opening tag belongs to its quoted attribute', () => {
  const src = '<reference url="A">A <reference title="</reference>" url="B">B</reference>';
  const tags = tokenAt(reader.lexer(src), 0, 'paragraph').tokens.filter(isTag);
  assert.deepStrictEqual(
    tags.map((t) => t.attributes),
    [{ url: 'B', title: '</reference>' }],
  );
  assert.equal(tags[0]?.text, 'B');
  replay(src);
});

test('a quote marker on the next line ends a masked table cell', () => {
  for (const text of ['<stock>X', '<refe']) {
    const src = `> A|B\n> -|-\n> <stock>a|b</stock>|${text}\n>`;
    const quote = tokenAt(reader.lexer(src), 0, 'blockquote');
    const row = tokenAt(quote.tokens, 0, 'table').rows[0];
    assert.equal(
      row?.[1]?.tokens.some((t) => isTag(t) || isPendingTag(t)),
      false,
    );
    replay(src);
  }
});

test('container line endings survive trimming a list inside a quote', () => {
  for (const before of ['> - # A ', '> - A|B\n>   -|-\n>   a|']) {
    const src = `${before}<stock>X\n>`;
    assert.deepStrictEqual(reader.lexer(src), marked.lexer(src));
    replay(src);
  }
});

test('a non-ASCII lookalike does not complete an ASCII closing tag', () => {
  const src = 'See <stock>A</stocK>';
  const stream = createIncrementalLexer(settings);
  stream.write('See <stock>A');
  assert.deepStrictEqual(stream.write('</stocK>'), reader.lexer(src));
  const tag = tokenAt(stream.end(), 0, 'paragraph').tokens[1];
  assert.ok(tag && isTag(tag) && !tag.done);
  assert.equal(tag.text, 'A</stocK>');
  replay(src);
});

test('completed references remain shared and their bodies are excluded from the next inline job', () => {
  const reference = '<reference url="https://example.org/part_one">证据 | **literal**</reference>';
  const start = `报告 ${reference.repeat(10)}`;
  const stream = createIncrementalLexer(settings);
  const first = stream.write(start);
  const old = tokenAt(first, 0, 'paragraph').tokens.filter(isTag);
  assert.equal(old.length, 10);
  let source = start;
  for (const chunk of [
    '<ref',
    'erence url="a_b">',
    '甲',
    ' **文字**',
    '乙',
    '</ref',
    'erence>',
    ' 下一段',
  ]) {
    source += chunk;
    const before = stream.stats;
    const actual = stream.write(chunk);
    assert.deepStrictEqual(actual, reader.lexer(source));
    const current = tokenAt(actual, 0, 'paragraph').tokens.filter(isTag);
    for (const [index, tag] of old.entries()) assert.strictEqual(current[index], tag);
    assert.equal(stream.stats.lexCalls, before.lexCalls);
    assert.ok(stream.stats.inlineUnits - before.inlineUnits <= source.length - start.length);
    if (['甲', ' **文字**', '乙', '</ref', 'erence>'].includes(chunk))
      assert.equal(stream.stats.inlineCalls, before.inlineCalls);
  }
  assert.deepStrictEqual(first, reader.lexer(start));
  for (const edge of [
    'x_：<stock>X</stock>tail_',
    'A <stock>a <stock title="</stock>">B</stock>',
    '`A <stock>visible`',
    '<stock>a</sX>z</stock>',
  ]) {
    replay(edge);
  }
});

test('emphasis immediately after an atom retains its punctuation context', () => {
  for (const suffix of ['*!**', '_!__', '*</i>>|**', '**!**', '~~!~~~', '*a**']) {
    replay(`<stock>X</stock>${suffix}`);
    replay(`a_：<stock><stock>X</stock>${suffix}`);
  }
});

test('a retained word gap after a tag is whitespace for the next delimiter run', () => {
  const tags = { stock: {} };
  const full = new Marked(createMarkdownExtension({ tags }));
  for (const target of ['<stock/>', '<i>']) {
    const src = `<stock/> _${target}`;
    const stream = createIncrementalLexer({ tags });
    stream.write(src);
    assert.deepStrictEqual(stream.write('__'), full.lexer(`${src}__`));
  }
});

test('underscores inside the first literal do not invalidate the CJK cursor', () => {
  for (const leading of ['', 'See ', '甲 ', '<stock>X</stock> and ']) {
    const stream = createIncrementalLexer(settings);
    let src = `${leading}<reference url="x_y">`;
    stream.write(src);
    const before = stream.stats;
    for (const chunk of ['x_：', 'a', '_', '</ref', 'erence>']) {
      src += chunk;
      assert.deepStrictEqual(stream.write(chunk), reader.lexer(src));
      assert.equal(stream.stats.lexCalls, before.lexCalls);
      assert.equal(stream.stats.inlineCalls, before.inlineCalls);
    }
  }
});

test('a final line of prose and literal tags can skip the block queue', () => {
  const tag = '<stock>A</stock>';
  for (const source of [
    '甲 ' + tag + '<reference url="x">*text*</reference>',
    '𝒳 ' + tag + ' <ref',
    '## Title\n\nSee ' + tag + ' <stock>X</st',
  ]) {
    const stream = createIncrementalLexer(settings);
    assert.deepStrictEqual(stream.write(source), reader.lexer(source));
    assert.equal(stream.stats.lexCalls, 0);
    assert.equal(stream.stats.inlineCalls, 0);
    replay(source + '\n---');
  }
  for (const source of [
    'See <a href="/">link</a> ' + tag,
    'See *text* ' + tag,
    'See \\' + tag,
    'See ' + tag + '\n\nNext',
    'See ' + tag + '\u2028x',
    'See ' + tag + '\u2029x',
    '> See ' + tag,
  ]) {
    const stream = createIncrementalLexer(settings);
    assert.deepStrictEqual(stream.write(source), reader.lexer(source));
    assert.ok(stream.stats.lexCalls > 0, source);
  }
});
