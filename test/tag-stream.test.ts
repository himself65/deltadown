import assert from 'node:assert/strict';
import { Marked, marked, type TokensList } from 'marked';
import {
  createIncrementalLexer,
  createMarkdownExtension,
  isPendingTag,
  isTag,
} from 'marked-incremental';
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
        reader.walkTokens(reader.lexer(input), (t) => {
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
