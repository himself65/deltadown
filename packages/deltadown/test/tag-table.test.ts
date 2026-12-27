import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension, isTag } from 'deltadown';
import { Marked, marked } from 'marked';
import { test } from 'vitest';
import { tokenAt } from './tokens.ts';

const settings = { tags: { tool_result: {}, antArtifact: { attributes: ['title', 'url'] } } };
const reader = new Marked(createMarkdownExtension(settings));

test('literal declarations accept prompt names and reject code or block grammar', () => {
  for (const name of [
    'script',
    'title',
    'Pre',
    'section',
    'summary',
    'div',
    'a:b',
    '0foo',
    '_foo',
  ]) {
    assert.throws(() => createMarkdownExtension({ tags: { [name]: {} } }), TypeError);
  }
  assert.throws(() => createMarkdownExtension({ tags: { Foo: {}, foo: {} } }), TypeError);
  for (const rule of [{ content: 'markdown' }, { tokenizer: () => undefined }, ['href'], null]) {
    assert.throws(
      () => Reflect.apply(createIncrementalLexer, null, [{ tags: { test: rule } }]),
      TypeError,
    );
  }
});

test('pipes are literal inside complete tags in headers, rows and attribute values', () => {
  const raw =
    '<AntArtifact title="a|b > c" url=https://example.org/?a=1>甲 | 乙\\|丙</antartifact>';
  const header = '| <tool_result>h|i</tool_result> | b | c |\n| :- | :-: | -: |\n';
  const src = `${header}| \uE000\uE001 \\| 1 | ${raw} | end |\n| 2 | <ANTARTIFACT title="a|b"/> | 3 |`;
  const stream = createIncrementalLexer(settings);
  for (let i = 1; i <= src.length; i++)
    assert.deepStrictEqual(stream.write(src.charAt(i - 1)), reader.lexer(src.slice(0, i)));
  const table = tokenAt(stream.end(), 0, 'table');
  assert.equal(table.raw, src);
  assert.deepStrictEqual(table.align, ['left', 'center', 'right']);
  assert.equal(table.header[0]?.text, '<tool_result>h|i</tool_result>');
  assert.deepStrictEqual(
    table.rows[0]?.map((cell) => cell.text),
    ['\uE000\uE001 | 1', raw, 'end'],
  );
  assert.deepStrictEqual(table.rows[0][1]?.tokens, [
    {
      type: 'tag',
      name: 'antArtifact',
      attributes: { title: 'a|b > c', url: 'https://example.org/?a=1' },
      raw,
      text: '甲 | 乙\\|丙',
      done: true,
    },
  ]);
  const self = table.rows[1]?.[1]?.tokens[0];
  assert.ok(self && isTag(self) && self.done && self.text === '');
  for (const doc of [header + raw, 'plain', src])
    assert.deepStrictEqual(stream.update(doc), reader.lexer(doc));
});

test('quoted code, comments and escaped openers do not hide GFM separators', () => {
  for (const body of [
    '`<tool_result>1|2</tool_result>`',
    '<!-- <tool_result>1|2</tool_result> -->',
    '\\<tool_result>1|2</tool_result>',
  ]) {
    const src = `a|b|c\n-|-|-\n${body}|end`;
    const cells = tokenAt(reader.lexer(src), 0, 'table').rows[0];
    assert.deepStrictEqual(
      cells?.map((c) => c.text),
      tokenAt(marked.lexer(src), 0, 'table').rows[0]?.map((c) => c.text),
    );
  }
});

test('backticks and comments in adjacent columns cannot consume a literal cell', () => {
  for (const [a, b] of [
    ['`', '`'],
    ['`<', '`'],
    ['x<!--', '-->'],
    ['x<i title="', '">'],
  ]) {
    const body = '<tool_result>a|b</tool_result>';
    const src = `a|b|c\n-|-|-\n${String(a)}|${body}|${String(b)}`;
    assert.equal(tokenAt(reader.lexer(src), 0, 'table').rows[0]?.[1]?.text, body);
  }
});

test('a row with a changing literal replays the header and active row only', () => {
  const header = 'a|b\n-|-\n';
  const stable = header + 'x|<tool_result>A|B</tool_result>\n'.repeat(24);
  const stream = createIncrementalLexer(settings);
  const first = stream.write(stable);
  const rows = tokenAt(first, 0, 'table').rows;
  let suffix = '';
  for (const chunk of [
    '|a|<',
    'tool_result>甲',
    '|乙',
    '</tool_result>',
    '|',
    '\n',
    '|b|**two**|',
  ]) {
    suffix += chunk;
    const before = stream.stats;
    const tokens = stream.write(chunk);
    assert.deepStrictEqual(tokens, reader.lexer(stable + suffix));
    const next = tokenAt(tokens, 0, 'table').rows;
    for (const [index, row] of rows.entries()) assert.strictEqual(next[index], row);
    assert.ok(stream.stats.lexUnits - before.lexUnits <= header.length + suffix.length);
  }
  for (const chunk of ['\n|c|<', 'a href="u">', 'text|\n|http://example.org|x|', '\n\nnext']) {
    suffix += chunk;
    assert.deepStrictEqual(stream.write(chunk), reader.lexer(stable + suffix));
  }
  assert.deepStrictEqual(first, reader.lexer(stable));
});
