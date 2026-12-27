import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Marked, type Token, type TokensList } from 'marked';
import { test } from 'vitest';
import { tokenAt } from './tokens.ts';

// Quotes, list items and paragraphs of several lines keep their finished
// parts while links and declared tags arrive inside them.
const tags = { stock: {}, reference: { attributes: ['url'] } };
const rules = { singleTilde: false, cjkEmphasis: true, cjkUrlBoundary: true };

function session(options: Parameters<typeof createIncrementalLexer>[0] = { tags, ...rules }) {
  const stream = createIncrementalLexer(options);
  const renderer = new Marked(createIncrementalLexer(options).extension);
  const reader = new Marked(createMarkdownExtension(options));
  const history: [TokensList, TokensList][] = [];
  let source = '';
  return {
    write(chunk: string) {
      source += chunk;
      const before = stream.stats;
      const tokens = stream.write(chunk);
      const after = stream.stats;
      const full = reader.lexer(source);
      assert.deepStrictEqual(tokens, full, source);
      assert.equal(renderer.parse(source), reader.parse(source), source);
      history.push([tokens, full]);
      const units = after.lexUnits - before.lexUnits + (after.inlineUnits - before.inlineUnits);
      return { tokens, units };
    },
    finish() {
      for (const [previous, expected] of history) assert.deepStrictEqual(previous, expected);
    },
  };
}

function replay(parts: readonly string[], options?: Parameters<typeof session>[0]) {
  const { write, finish } = session(options);
  for (const part of parts) write(part);
  finish();
}

const cite = (i: number) =>
  `甲${String(i)}<reference url="https://a.io/x_${String(i)}">出处_${String(i)}</reference>，见 <stock>A_${String(i)}</stock> 和 [丙](https://b.io/y_${String(i)})。`;
const quoted = (tokens: readonly Token[]) => tokenAt(tokens, 0, 'blockquote').tokens;
const item = (tokens: readonly Token[]) => tokenAt(tokens, 0, 'list').items[0]?.tokens ?? [];

for (const [name, start, next, first] of [
  ['a quoted paragraph', '> ', ' ', undefined],
  ['quoted lines', '> ', '\n> ', undefined],
  ['quoted paragraphs', '> ', '\n>\n> ', (t: Token[]) => quoted(t)[0]],
  ['a quoted list', '> - ', '\n> - ', (t: Token[]) => tokenAt(quoted(t), 0, 'list').items[0]],
  ['nested quotes', '> > ', '\n> >\n> > ', (t: Token[]) => quoted(quoted(t))[0]],
  ['item paragraphs', '- 甲\n\n  ', '\n\n  ', (t: Token[]) => item(t)[2]],
  ['item lines', '- ', '\n  ', undefined],
  ['a nested list', '- 甲\n  - ', '\n  - ', (t: Token[]) => tokenAt(item(t), 1, 'list').items[0]],
  ['lines after a nested list', '- 甲\n  - 乙\n\n  ', '\n  ', undefined],
  ['a quote in an item', '- > ', '\n  >\n  > ', (t: Token[]) => quoted(item(t))[0]],
  ['a list in a quoted item', '> - 甲\n>   - ', '\n>   - ', undefined],
  ['paragraph lines', '', '\n', undefined],
  ['a paragraph with underscores in its links', '', ' ', undefined],
] as const) {
  test(`${name}: a write re-reads the last citation only`, () => {
    const { write, finish } = session();
    write(start + cite(0));
    let saved: Token | undefined;
    for (let i = 1; i <= 20; i++) {
      const text = next + cite(i);
      for (let at = 0; at < text.length; at += 9) {
        const { tokens, units } = write(text.slice(at, at + 9));
        // The first two parts may still choose the state to continue from.
        if (i < 3) continue;
        assert.ok(units <= 2 * text.length, `${String(units)} units at ${String(i)}`);
        if (!first) continue;
        const kept = first(tokens);
        assert.ok(kept);
        saved ??= kept;
        assert.strictEqual(kept, saved);
      }
    }
    finish();
  });
}

test('a tag that is open at a line end closes with its heading, row or paragraph', () => {
  for (const parts of [
    ['> # 甲 <stock>N', '\n', '> 乙</stock>'],
    ['> # 甲 <reference url="u"', '\n', '> 乙'],
    ['> |a|b|\n> |-|-|\n> |c|<stock>N', '\n', '> |d|</stock>|'],
    ['> |a|b|\n> |-|-|\n> |<sto', '\n', '> |ck>|'],
    ['> 甲 <stock>N', '\n', '> 乙</stock> 丙'],
    ['> 甲 <stock>N', '\n', '>', '\n', '> 乙</stock>'],
    ['甲 <stock>N', '\n\n乙</stock>'],
    ['甲 <stock>N\n', '\n乙</stock>'],
    ['甲', ' <stock\n\n乙'],
    ['甲\n<stock>N', '\n', '\n', '乙</stock>'],
    ['甲\n乙 <stock', '\n\n丙'],
    ['- 甲\n\n  乙 <stock>N', '\n\n', '  丙</stock>'],
    ['- 甲\n\n  乙', ' <stock>N\n\n', '  丙</stock>'],
    ['- 甲\n\n  乙 <reference url="u"', '\n', '\n', '  丙'],
  ])
    replay(parts);
});

test('an HTML name at a line end interrupts a paragraph as soon as Marked can see it', () => {
  // Marked needs a separator after most block names and none after four of them.
  for (const name of ['tr', 'p', 'div', '/p', 'pre', 'script', 'style', 'textarea', 'preview'])
    for (const options of [undefined, { tags }, { tags, ...rules }])
      for (const gap of ['\n', '\n\n', ' ', '>']) {
        replay(['甲\n', `<${name}`, gap, '乙'], options);
        replay(['a\nb\n<', name, `${gap}c`, '\n\nd'], options);
        replay(['> a', `\n> <${name}`, gap, '> b'], options);
      }
});

test('lines without a plain marker return the quote to the outer lexer', () => {
  for (const line of ['乙', ' > 乙', '>\t乙', '\u2028> 乙', '\u2029乙', '\n> 乙'])
    replay(['> 甲 <stock>N</stock>', '\n> [丙](u)', `\n${line}`, '</stock>', '\n> 丁']);
});

test('raw HTML in an item can still change how later links are read', () => {
  for (const parts of [
    ['- <a >\n\n  w', 'ww.a.io'],
    ['- 甲\n\n  乙', '<a >\n\n  丙', ' www.a.io', '</a> www.b.io'],
    ['- <stock><a ></stock>\n\n  w', 'ww.a.io'],
  ])
    replay(parts);
});

test('only an underscore in prose can reopen a finished part under the CJK rules', () => {
  for (const parts of [
    ['中_“c', '_'],
    ['<stock>A_1</stock>中_“', 'x”', '_'],
    ['甲 <reference url="a_b">T_</reference>，', '_乙', '_ 丙'],
    ['- [x_y](a_b)：中_“', 'x”_'],
    ['中文\n[x_y](a_b)', '\n中_“x', '”_'],
    // The rule looks behind a variation selector at the mark before it.
    ['）\ufe00*', '“', '*'],
    ['甲。\ufe01*“', '乙*'],
  ])
    replay(parts);
});

test('emphasis beside a tag sees the closing bracket of the tag', () => {
  for (const parts of [
    ['<stock/>', '*/**'],
    ['<stock/>', '__*\n甲_'],
    ['甲\n<stock/>', '*>**'],
    ['甲\n<stock>N</stock>', '**“*', '乙**'],
  ])
    for (const options of [{ tags }, { tags, ...rules }]) replay(parts, options);
});

test('an item can start with anything but a thematic break', () => {
  for (const start of [
    '<stock>N</stock> ',
    '18% ',
    '“甲”',
    '$5 ',
    '**18%** ',
    '_甲_ ',
    '> ',
    '# ',
  ]) {
    const { write, finish } = session();
    let saved: Token | undefined;
    for (let i = 0; i < 20; i++) {
      const text = `${i ? '\n' : ''}- ${start}${cite(i)}`;
      for (let at = 0; at < text.length; at += 9) {
        const { tokens, units } = write(text.slice(at, at + 9));
        if (i < 2) continue;
        assert.ok(
          units <= 3 * text.length,
          `${String(units)} units at ${String(i)} after ${start}`,
        );
        const kept = tokenAt(tokens, 0, 'list').items[0];
        saved ??= kept;
        assert.strictEqual(kept, saved);
      }
    }
    finish();
  }
});

test('the first line of an item can still turn into a thematic break or a task', () => {
  for (const parts of [
    ['- 甲\n- -', ' -', '\n  乙'],
    ['- 甲\n- - ', '-', '\n- 乙'],
    ['* 甲\n* **', '\n* 乙'],
    ['- 甲\n- *', '*', '乙', '** 丙'],
    ['- [', ' ', ']', ' ', '甲', '\n  乙', ' 丙'],
    ['- [ ] =\n  -', '[', '\n  甲'],
    ['- [ ]\n  甲', ' 乙', '\n  丙'],
    // The checkbox leaves the last text that looks like a task.
    ['- [ ] 甲\n- # 乙\n  [ ]', ' 丙', '丁'],
  ])
    replay(parts);
});

test('a line in an item can start a block that a paragraph would absorb', () => {
  for (const parts of [
    ['- 甲\n  乙', '\n  *', ' 丙'],
    ['- 甲\n  乙', '\n  2.', ' 丙'],
    ['- 甲\n  乙', '\n      丙', '\n  丁'],
    ['- 甲\n  <', 'd', 'iv', ' 乙'],
    ['- 甲\n  乙', '\n  </div', '>'],
    // A line separator turns a heading back into prose.
    ['- 甲', '\n  # 乙', '\u2028丙'],
    ['- 甲', '\n  # 乙', '\n  丙', '\u2028丁'],
  ])
    for (const options of [undefined, { tags }, { tags, ...rules }]) replay(parts, options);
});

test('a nested list ends the mode in which an item reads its lines', () => {
  for (const parts of [
    ['- 甲\n  - 乙', '\n\n  丙', '\n  2. 丁', '\n  戊'],
    ['- # 甲\n\n  - 乙', '\n\n  丙', '\n  2. 丁'],
    // This list turns into a thematic break.
    ['- # 甲\n  - -', ' -', '\n  乙', '\n  2. 丙'],
    // A line without a marker continues the list in the quote.
    ['- > - 甲\n  乙\n  # 丙', '\n  丁', '\n  2. 戊'],
    ['- > - 甲\n  乙\n\n  丙', ' 丁', '\n  2. 戊'],
    ['- > 甲\n  乙\n\n  丙', ' 丁', '\n  2. 戊'],
    // The list is loose, but its lines still start like blocks.
    ['- 甲\n\n  乙', '\n  *', ' 丙'],
    ['- 甲\n\n  乙', '\n\n  丙', '\n  *'],
  ])
    replay(parts);
});

test('a blank line in the last item changes every item of the list', () => {
  for (const parts of [
    ['- 甲\n- 乙\n  - 丙', '\n\n  丁', '戊', '\n\n  己'],
    ['- 甲\n- # 乙', '\n\n  丙', '丁'],
    // The gap closes again when the next line joins the nested list before it.
    ['- 甲\n- 1.\n\n  1', '.', ' 乙', '\n  丙'],
    ['2. -\n\n   - --', '>', ' 甲'],
  ])
    replay(parts);
});

test('an item returns to the outer lexer when its projection is unclear', () => {
  for (const parts of [
    ['- 甲\n  - 乙', '\n 丙', '丁', '\n  戊'],
    ['10. 甲\n    - 乙', '\n   丙', '丁'],
    ['- 甲\n  - 乙', '\n\t- 丙', '丁'],
    ['- 。', '\n  \t*', '甲'],
    ['- 甲\n  - 乙', '\n\n丙', '丁'],
    // Marked trims this white space from the list, then shows it as a paragraph.
    ['-', ' ', ' >', '\u2028'],
    ['- 甲\n  - 乙', '\u2028', '丙'],
    ['- 甲\n  - 乙', '\u00a0', '\n', '  丙'],
    ['- <a >\n- 甲\n  - w', 'ww.a.io', ' 乙'],
    ['- 甲\n  - 乙 <stock>N', '\n', '  丙</stock>'],
    ['- 甲\n  - 乙 <stock>N', '\n\n', '  丙</stock>'],
  ])
    replay(parts);
});

test('a gap in an item of a loose list does not re-read the other items', () => {
  for (const gap of ['\n\n', '\n']) {
    const { write, finish } = session();
    write('- 甲\n\n  乙');
    for (let i = 0; i < 30; i++) {
      for (const part of [`${gap}- **丙**`, '丁', '\n\n  戊己', '庚辛']) {
        const { units } = write(part);
        if (i > 1) assert.ok(units <= 60, `${String(units)} units at ${String(i)}`);
      }
    }
    finish();
  }
});

test('a new line of plain text does not re-read the item above it', () => {
  for (const next of ['\n  - ', '\n  1. ', '\n    - ']) {
    const { write, finish } = session();
    write('- 甲\n  - 乙');
    for (let i = 0; i < 30; i++) {
      const { units } = write(`${next}丙丁戊己庚`);
      if (i > 1) assert.ok(units <= 60, `${String(units)} units at ${String(i)}`);
    }
    finish();
  }
});
