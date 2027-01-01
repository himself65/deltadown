import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension, isTag } from 'deltadown';
import { Marked, Parser, Renderer, type TokensList } from 'marked';
import { test, vi } from 'vitest';
import { tokenAt } from './tokens.ts';

const settings = {
  tags: { stock: {}, reference: { attributes: ['url'] } },
  cjkEmphasis: true,
  singleTilde: false,
  cjkUrlBoundary: true,
};
const reader = new Marked(createMarkdownExtension(settings));
const start = '## Sample\n\n按 `(x - y) / y`，本期为 `20%`。<reference url="a>b">';
const close = '</reference>';

function editHistory(inputs: string[]) {
  const stream = createIncrementalLexer(settings);
  const html = new Marked(createIncrementalLexer(settings).extension);
  const history: [TokensList, TokensList][] = [];
  for (const input of inputs) {
    const actual = stream.update(input);
    const expected = reader.lexer(input);
    assert.deepStrictEqual(actual, expected, input);
    assert.equal(html.parse(input), reader.parse(input), input);
    history.push([actual, expected]);
  }
  stream.reset();
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
}

test('updates only a final literal body and keeps code spans, attributes and older snapshots', () => {
  const stream = createIncrementalLexer(settings);
  const first = stream.update(start + close);
  const before = tokenAt(first, -1, 'paragraph');
  const original = before.tokens.at(-1);
  assert.ok(original && isTag(original));
  const cost = stream.stats;
  for (const text of ['季度末', '原文 **literal** & symbols', '🙂', '']) {
    const source = start + text + close;
    const updated = stream.update(source);
    assert.deepStrictEqual(updated, reader.lexer(source));
    assert.strictEqual(updated[0], first[0]);
    const paragraph = tokenAt(updated, -1, 'paragraph');
    assert.notStrictEqual(paragraph, before);
    for (const [i, token] of before.tokens.slice(0, -1).entries()) {
      assert.strictEqual(paragraph.tokens[i], token);
    }
    const tag = paragraph.tokens.at(-1);
    assert.ok(tag && isTag(tag));
    assert.notStrictEqual(tag, original);
    assert.strictEqual(tag.attributes, original.attributes);
    assert.strictEqual(stream.update(source), updated);
  }
  assert.deepStrictEqual(stream.stats, { ...cost, writes: cost.writes + 4 });
  assert.deepStrictEqual(first, reader.lexer(start + close));
  assert.deepStrictEqual(stream.write(' **next**'), reader.lexer(start + close + ' **next**'));
});

test('editing the last literal keeps earlier closed tags and reads no Markdown again', () => {
  const lead = '观察 <stock>ABC</stock> <reference url="x">';
  const quote = '原文 **literal** & 🙂';
  const stream = createIncrementalLexer(settings);
  const first = stream.update(lead + close);
  const stock = tokenAt(first, 0, 'paragraph').tokens[1];
  assert.ok(stock && isTag(stock));
  const before = stream.stats;
  const inputs = [lead + close];
  for (let i = 1; i <= quote.length; i++) {
    const source = lead + quote.slice(0, i) + close;
    inputs.push(source);
    const result = stream.update(source);
    assert.deepStrictEqual(result, reader.lexer(source), source);
    assert.strictEqual(tokenAt(result, 0, 'paragraph').tokens[1], stock);
  }
  assert.deepStrictEqual(stream.stats, { ...before, writes: before.writes + quote.length });
  const final = lead + quote + close;
  editHistory([...inputs, final + ' [id]', final + ' [id]\n\n[id]: /late']);
});

test('other earlier markup, changed siblings or unsafe literal bodies use the lexer', () => {
  const fixed = 'See <stock>ABC</stock> ';
  const ref = '<reference url="x">';
  for (const [lead, next, text] of [
    ...[
      'See <b>ABC</b> ',
      'See <stock/> ',
      'See <stock id="a">ABC</stock> ',
      'See <stock>miq0</stock> ',
      'See <stock><b>ABC</b></stock> ',
      'See <stock>ABC</stock> `code` ',
      'See \\<stock>ABC</stock> ',
    ].map((gap) => [gap, gap, 'new'] as const),
    [fixed, fixed.replace('ABC', 'XYZ'), 'new'],
    [fixed, fixed, 'a <stock>B</stock>'],
    [fixed, fixed, 'miq0'],
    [fixed, fixed, 'a\nb'],
  ] as const) {
    const old = lead + ref + close;
    const fresh = next + ref + text + close;
    const stream = createIncrementalLexer(settings);
    stream.update(old);
    assert.deepStrictEqual(stream.update(fresh), reader.lexer(fresh), fresh);
    assert.equal(stream.stats.writes, 1, fresh);
    editHistory([old, fresh, fresh + ' **next**', old]);
  }
});

test('a cached paragraph cannot conceal an edited last tag, even across skipped renders', () => {
  const stream = createIncrementalLexer(settings);
  const html = new Marked(stream.extension);
  const original = start + 'original' + close;
  const revised = start + 'a & b' + close;
  assert.equal(html.parse(original), reader.parse(original));
  const expected = reader.parse(revised + ' now');
  const code = vi.spyOn(Renderer.prototype, 'codespan');
  try {
    stream.update(revised);
    assert.equal(html.parse(revised + ' now'), expected);
    assert.equal(code.mock.calls.length, 0);
  } finally {
    code.mockRestore();
  }
  editHistory([original, revised, start + close, original, original + '\n\nNext']);
});

test('a tag rejoins the HTML cache once text follows it', () => {
  const html = new Marked(createIncrementalLexer(settings).extension);
  const original = start + 'a & b' + close;
  const expected = reader.parse(original + ' new');
  assert.equal(html.parse(original), reader.parse(original));
  assert.equal(html.parse(original + ' n'), reader.parse(original + ' n'));
  const inline = vi.spyOn(Parser.prototype, 'parseInline');
  try {
    assert.equal(html.parse(original + ' new'), expected);
    assert.equal(
      inline.mock.calls.some(([spans]) => spans.some(isTag)),
      false,
    );
  } finally {
    inline.mockRestore();
  }
});

test('changes to context, competing syntax or a different block use normal snapshot parsing', () => {
  for (const [left, right] of [
    ['p <stock>A</stock>', 'p <stock>A</stock>!'],
    ['p <stock/>', 'p <stock>new</stock>'],
    ['p <stock>old</stock>', 'q <stock>new</stock>'],
    ['p <stock>old</stock>', 'p <stock>new</STOCK>'],
    ['p <stock>old</stock>', 'p <stock>new'],
    ['p <stock>old</stock>', 'p <stock>new <stock>B</stock>'],
    ['p <stock>old</stock>', 'p <stock>new\n\n# Next</stock>'],
    ['p `code <stock>A</stock>', 'p `code <stock>`</stock>'],
    ['[a\n\np <stock>A</stock>', '[a\n\np <stock>]: /url</stock>'],
    ['- p <stock>A</stock>', '- p <stock>B</stock>'],
    ['> p <stock>A</stock>', '> p <stock>B</stock>'],
    ['a|b\n-|-\np|<stock>A</stock>', 'a|b\n-|-\np|<stock>B|C</stock>'],
    ['[id]: /x\n\np <stock>A</stock>', '[id]: /x\n\np <stock>B</stock>'],
    [start + close, start.replace('a>b', 'other') + 'new' + close],
  ] as const) {
    editHistory([left, right, right + ' *text*', right + '\n\n[label]: /url', left]);
  }
});

test('repeated tag edits recheck the frame after appends, resets and unsafe replacements', () => {
  const lead = 'See <stock>A</stock> <reference url="x">';
  const old = lead + close;
  const first = lead + 'one' + close;
  const second = lead + 'two' + close;
  for (const invalid of [
    second.replace('A', 'B'),
    second.replace('url="x"', 'url="y"'),
    second.replace('two', 'x <stock>B</stock>'),
    second.replace('two', 'miq0'),
    second.replace('two', 'x\ny'),
    second.replace('two', '[label]'),
    second.replace(close, '</REFERENCE>'),
    second.slice(0, -1),
  ]) {
    const stream = createIncrementalLexer(settings);
    for (const source of [old, first, second]) stream.update(source);
    assert.equal(stream.stats.writes, 3);
    assert.deepStrictEqual(stream.update(invalid), reader.lexer(invalid), invalid);
    assert.equal(stream.stats.writes, 1, invalid);
    editHistory([old, first, second, invalid, first, second]);
  }

  // An appended tag must validate the earlier attribute-bearing pair again.
  const appended = second + ' <stock>XYZ</stock>';
  const changed = appended.replace('XYZ', 'Q');
  const stream = createIncrementalLexer(settings);
  for (const source of [old, first, second, appended]) stream.update(source);
  assert.deepStrictEqual(stream.update(changed), reader.lexer(changed));
  assert.equal(stream.stats.writes, 1);
  editHistory([old, first, second, appended, changed, second]);
  stream.reset();
  stream.update(appended);
  assert.deepStrictEqual(stream.update(changed), reader.lexer(changed));
  assert.equal(stream.stats.writes, 1);
});
