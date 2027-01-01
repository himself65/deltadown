import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Lexer, Marked, type TokensList } from 'marked';
import { test, vi } from 'vitest';
import { tokenAt } from './tokens.ts';

const settings = {
  tags: { stock: {}, reference: { attributes: ['url', 'title'] } },
  cjkEmphasis: true,
  singleTilde: false,
  cjkUrlBoundary: true,
};
const full = new Marked(createMarkdownExtension(settings));

function replay(parts: string[]) {
  const stream = createIncrementalLexer(settings);
  const parser = new Marked(createIncrementalLexer(settings).extension);
  const history: [TokensList, TokensList][] = [];
  let src = '';
  for (const part of parts) {
    src += part;
    const before = full.lexer(src);
    const actual = stream.write(part);
    assert.deepStrictEqual(actual, before, src);
    assert.equal(parser.parse(src), full.parse(src), src);
    history.push([actual, before]);
  }
  for (const [snapshot, expected] of history) assert.deepStrictEqual(snapshot, expected);
  return stream;
}

test('hyphenated phrases and unfinished words can skip the inline lexer', () => {
  for (const parts of [
    ['Read **pre-order** now'],
    ['Read **pre-', 'order** now'],
    ['Try *state-of-the-ar', 't* tools'],
    ['读**东-西**，', '继续'],
    ['看~~pre-2025 方案~~。'],
    ['Mix **Café-42** now'],
    ['Text `pre-', 'order` ok'],
  ]) {
    const { stats } = replay(parts);
    assert.equal(stats.lexCalls + stats.inlineCalls, 0, parts.join(''));
  }
});

test('an unfinished Unicode word stays literal until its delimiter arrives', () => {
  for (const parts of [
    ['提示：**消', '息', '**。'],
    ['从*東-', '西*到'],
    ['看~~旧版', '~~。'],
    ['看`한국', '`后'],
    ['Read **𝒳', '42** now'],
  ]) {
    const { stats } = replay(parts);
    assert.equal(stats.inlineCalls + stats.lexCalls, 0, parts.join(''));
  }
  for (const parts of [
    ['看**消', '息*'],
    ['Read **中', '文@example.com**'],
    ['提示：**东', '_西**'],
    ['看~~旧', '[方案](/x)~~'],
  ]) {
    assert.ok(replay(parts).stats.inlineCalls > 0, parts.join(''));
  }
});

test('a hyphen in a label or a change in inline context still uses the grammar', () => {
  for (const parts of [
    ['A **x--y**'],
    ['A **x-**'],
    ['A **-x**'],
    ['中**a-b**end'],
    ['See [a-b](/go)'],
    ['See [**pre-', 'order**](/go)'],
    ['Read **pre-', 'order@example.com**'],
    ['Try **re-', 'order**', '@domain.org'],
  ]) {
    assert.ok(replay(parts).stats.inlineCalls > 0, parts.join(''));
  }
});

test('adjacent literal and pending tags in plain prose skip the masked inline parse', () => {
  const src = '看<stock>A</stock><reference url="test">**x** & y</reference>。<sto';
  const expected = full.lexer(src);
  const stream = createIncrementalLexer(settings);
  const inline = vi.spyOn(Lexer.prototype, 'inlineTokens');
  try {
    assert.deepStrictEqual(stream.write(src), expected);
    assert.equal(inline.mock.calls.length, 0);
  } finally {
    inline.mockRestore();
  }
});

test('mixed Markdown or inherited HTML state still goes through the surrounding grammar', () => {
  for (const prefix of [
    '**bold ',
    '[title ',
    'x@example.com ',
    'www.example.com ',
    'a &amp; ',
    '\\',
    '`code ',
    '<code>\n\n',
    '<a href="x">\n\n',
    'first  \n',
    'first <span title="',
    'miq0 <unknown> ',
    '- [x] ',
    '| value |\n|---|\n| ',
  ]) {
    replay([prefix, '<sto', 'ck>**a**</stock>', ' word', '](url) ** ` |']);
  }
  replay(['看<st', 'ock>A</stock><reference url="', 'x">a', '</ref', 'erence>', ' **b**']);
});

test('a provisional bold label can settle without re-reading the list or losing real spaces', () => {
  for (const spaces of ['', ' ', '  ']) {
    for (const sep of ['\n', '\n\n']) {
      const parts = [`7. first${sep}8. **Item${spaces}`, ' 2*', '*', ' ', '说明', ' text'];
      const result = replay(parts);
      assert.equal(result.stats.lexCalls, 1);
      assert.equal(
        tokenAt(result.end(), 0, 'list').items[1]?.text,
        `**Item${spaces} 2** 说明 text`,
      );
    }
  }
});

test('provisional emphasis retreats on list interruptions, tasks and inherited context', () => {
  for (const [initial, delta] of [
    ['- **La', 'bel**\n  - nested'],
    ['- **La', 'bel**\n\n- loose'],
    ['- **La', '\ttext'],
    ['- **La', '<code>more'],
    ['- **La', '\r\n# Heading'],
    ['- [x] **La', 'bel** text'],
    ['[id]: /url\n\n- **La', 'bel** [id]'],
    ['- **La', 'bel** [id]\n\n[id]: /url'],
    ['- **', '*'],
    ['- **La\n', 'new line'],
  ] as const) {
    assert.ok(replay([initial, delta]).stats.lexCalls > 1);
  }
});

test('a reopened bold label keeps the CJK underscore rule across the first cut', () => {
  for (const gap of ['', ' ', '  ']) {
    const result = replay([`- **Item${gap}`, '2** 中_“x y', '”_']);
    assert.equal(result.stats.lexCalls, 1);
  }
});

test('a tight sibling consumes only the independent line and keeps settled inline nodes', () => {
  const initial = '- **价格** 上涨';
  const line = '- **风险';
  const stream = createIncrementalLexer(settings);
  const before = stream.write(initial);
  const cost = stream.stats.lexUnits;
  const after = stream.write(`\n${line}`);
  assert.equal(stream.stats.lexUnits - cost, line.length);
  assert.equal(
    tokenAt(after, 0, 'list').items[0]?.tokens,
    tokenAt(before, 0, 'list').items[0]?.tokens,
  );
  assert.deepStrictEqual(after, full.lexer(`${initial}\n${line}`));
  assert.deepStrictEqual(before, full.lexer(initial));
  for (const next of [line, '- ***', '- [x] ok', '  - nested', '+ new', '- x\n  > q', '- b\t']) {
    replay([initial, `\n${next}`, ' text', '\n\nend']);
  }
});

test('a blank table exit parses the next block and keeps a rewritten list behind the gap', () => {
  const table = '|a|b|\n|-|-|\n|x|y';
  const stream = createIncrementalLexer(settings);
  stream.write(table);
  const cost = stream.stats.lexUnits;
  const exit = stream.write(' |\n\n1');
  assert.equal(stream.stats.lexUnits - cost, 1);
  const prefix = `${table} |\n\n`;
  assert.deepStrictEqual(exit, full.lexer(`${prefix}1`));
  const first = stream.update(`${prefix}1. **A**`);
  const units = stream.stats.lexUnits;
  const item = '1. **ABC**';
  const updated = stream.update(prefix + item);
  assert.equal(stream.stats.lexUnits - units, 0);
  assert.equal(first[0], updated[0]);
  assert.deepStrictEqual(updated, full.lexer(prefix + item));
  assert.deepStrictEqual(first, full.lexer(`${prefix}1. **A**`));
  for (const next of ['|\n\n#', '|\n\n #', ' |\n|z|w|\n\n1', ' |\n\n', ' |\n\n[ref]: /u']) {
    replay([table, next, ' a', '\n\n[ref]']);
  }
});

test('editing a single bold item keeps its marker and rejects competing syntax', () => {
  const prefix = 'Intro.\n\n';
  const start = prefix + '7) **A**';
  const stream = createIncrementalLexer(settings);
  const before = stream.update(start);
  const cost = stream.stats;
  const history: [TokensList, TokensList][] = [];
  for (const body of ['AB', 'ABC 中文', 'A', 'A 7', 'A 𝒜']) {
    const source = prefix + '7) **' + body + '**';
    const actual = stream.update(source);
    const expected = full.lexer(source);
    assert.deepStrictEqual(actual, expected);
    assert.strictEqual(actual[0], before[0]);
    history.push([actual, expected]);
  }
  assert.equal(stream.stats.lexCalls, cost.lexCalls);
  assert.equal(stream.stats.inlineCalls, cost.inlineCalls);
  const extra = ' tail\n8) **next**';
  assert.deepStrictEqual(stream.write(extra), full.lexer(prefix + '7) **A 𝒜**' + extra));
  assert.deepStrictEqual(before, full.lexer(start));
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);

  for (const tail of [
    '7) **A  B**',
    '7) **AB** **B**',
    '7) **A*B**',
    '7) **A extra** ',
    '7) **A [link]**',
    '7) **A <stock>B</stock>**',
    '7) **A\n   more**',
    '7) **A new**\n8) B',
  ]) {
    stream.reset();
    stream.update(start);
    const units = stream.stats.lexUnits;
    const result = stream.update(prefix + tail);
    assert.deepStrictEqual(result, full.lexer(prefix + tail));
    assert.ok(stream.stats.lexUnits > units, tail);
  }
});

test('a settled link leaves the next list and table independent until a label can cross', () => {
  const link = '见 [示例](https://example.org)\n\n';
  for (const [body, delta, cost] of [
    ['- **价格** 说明', '。\n- **风险', 6],
    ['|a|b|\n|-|-|\n|x|y', ' |\n\n1', 1],
  ] as const) {
    const stream = createIncrementalLexer(settings);
    const first = stream.write(link + body);
    const before = stream.stats.lexUnits;
    const second = stream.write(delta);
    assert.equal(stream.stats.lexUnits - before, cost);
    assert.equal(first[0], second[0]);
    assert.deepStrictEqual(second, full.lexer(link + body + delta));
    for (const prior of [link, '[unclosed\n\n', '[a][id]\n\n', '[x\\]\n\n', '[id]: /url\n\n']) {
      replay([prior + body, delta, ' [id]', '\n\n[id]: /late']);
    }
  }
});

test('confirm a bare final bullet from the new suffix without revisiting the previous item', () => {
  for (const marker of ['-', '+', '*']) {
    const initial = `${marker} **摘要** 文字\n${marker}`;
    const stream = createIncrementalLexer(settings);
    const before = stream.write(initial);
    const units = stream.stats.lexUnits;
    const next = ' **Item ';
    const after = stream.write(next);
    assert.equal(stream.stats.lexUnits - units, marker.length + next.length);
    assert.equal(tokenAt(before, 0, 'list').items[0], tokenAt(after, 0, 'list').items[0]);
    assert.deepStrictEqual(after, full.lexer(initial + next));
    assert.deepStrictEqual(before, full.lexer(initial));
    for (const delta of [next, ' - -', ' * *', ' [x] task', ' <a>', 'text', '  \n\nend', ' _']) {
      replay([initial, delta, '2** test', '\n\n[id]: /url']);
    }
  }
});

test('a withheld bullet can arrive just after a list line feed', () => {
  const first = '- **A** body\n- **B** text\n';
  const next = '- **Label ';
  const stream = createIncrementalLexer(settings);
  const prior = stream.update(first);
  const units = stream.stats.lexUnits;
  const after = stream.update(first + next);
  assert.equal(stream.stats.lexUnits - units, next.length);
  assert.deepStrictEqual(prior, full.lexer(first));
  assert.deepStrictEqual(after, full.lexer(first + next));
  for (const end of ['\n', ' \n', '\n\n', '\t\n']) {
    for (const part of [
      next,
      '- - -',
      '---',
      '- [x] task',
      '* next',
      '- <a>',
      '- text\n  - child',
    ]) {
      replay(['- **A** body' + end, part, ' x', '\n\nend']);
    }
  }
});

test('a list edit must verify the whole prefix and the sibling boundary', () => {
  const start = 'Intro.\n\n- **First** one\n- **Se**';
  for (const tail of [
    '- **Fresh** one\n- **Second**',
    '- **First** one\n+ **Second**',
    '- **First** one\n- - -',
    '- **First** one\n- [x] Second',
    '- **First** one\n- Second <stock>A</stock>',
    '- **First** one\n- Second [label]',
    '- **First** one\n- Second\n  - nested',
    '- **First** one\n\n- Second',
    '- **First** one\n- Second\r\n# Heading',
  ]) {
    const stream = createIncrementalLexer(settings);
    const earlier = stream.update(start);
    const before = stream.stats;
    const input = 'Intro.\n\n' + tail;
    const snapshot = stream.update(input);
    assert.deepStrictEqual(snapshot, full.lexer(input));
    assert.ok(stream.stats.lexUnits - before.lexUnits > tail.length - tail.indexOf('\n') - 1, tail);
    const suffix = '\n\n[label]: /later';
    assert.deepStrictEqual(stream.write(suffix), full.lexer(input + suffix));
    assert.deepStrictEqual(snapshot, full.lexer(input));
    assert.deepStrictEqual(earlier, full.lexer(start));
  }
});

test('a failed list edit retries the full replacement even with an identical snapshot', () => {
  const stream = createIncrementalLexer(settings);
  const original = 'Intro.\n\n- First\n- **Tw**';
  const updated = 'Intro.\n\n- First\n- **Two**';
  const earlier = stream.update(original);
  const fault = vi.spyOn(Lexer.prototype, 'lex').mockImplementationOnce(() => {
    throw new Error('interrupted');
  });
  try {
    assert.throws(() => stream.update(updated), /interrupted/);
    assert.equal(fault.mock.calls[0]?.[0], '- **Two**');
  } finally {
    fault.mockRestore();
  }
  assert.deepStrictEqual(stream.update(updated), full.lexer(updated));
  assert.deepStrictEqual(stream.write(' more'), full.lexer(updated + ' more'));
  assert.deepStrictEqual(earlier, full.lexer(original));
});

test('moving a bold closer after a gap keeps the preceding paragraph', () => {
  const first = '先看 <stock>ABC</stock>。\n\n';
  const stream = createIncrementalLexer(settings);
  const saved = stream.update(first + '**交**');
  for (const text of ['**交付**', '**交付金额**', '**交付金额。** 下一步']) {
    const before = stream.stats;
    const actual = stream.update(first + text);
    assert.deepStrictEqual(actual, full.lexer(first + text));
    assert.strictEqual(actual[0], saved[0]);
    assert.equal(stream.stats.writes, before.writes + 1);
    assert.ok(stream.stats.lexUnits - before.lexUnits <= text.length);
  }
  assert.deepStrictEqual(saved, full.lexer(first + '**交**'));
  for (const text of ['* new', '***', '**另**', '** A', '**交** [x]\n\n[x]: /url']) {
    stream.update(first + '**交**');
    assert.deepStrictEqual(stream.update(first + text), full.lexer(first + text));
  }
});

test('a plain pipe header stays provisional until the delimiter row', () => {
  const line = ['|', ' 名称 ', '|', ' Value', ' |'];
  const stream = replay(line);
  assert.equal(stream.stats.lexCalls, 0);
  const old = stream.end();
  const delimiter = '\n|---|---:|\n| A | 3 |';
  const table = stream.write(delimiter);
  assert.deepStrictEqual(table, full.lexer(line.join('') + delimiter));
  assert.equal(table[0]?.type, 'table');
  assert.deepStrictEqual(old, full.lexer(line.join('')));
  for (const part of ['**value**', 'a\\|b', '<stock>A</stock>', '[key]', 'www.example.org']) {
    replay(['| ', part, ' | Next', ' |\r', '\n|---|---|', '\n| A | B |', '\n\n[key]: /label']);
  }
});

test('a list ending keeps its raw line break separate from the editable item', () => {
  const start = '1. First\n2. **价格** 上涨';
  for (const [delta, follow] of [
    ['。\n', '3. **成本** 下降'],
    ['\r', '\n   more'],
    ['\n\n下一段', ' [id]'],
  ] as const) {
    const stream = replay([start, delta]);
    assert.equal(stream.stats.lexCalls, 1);
    const before = stream.end();
    const original = start + delta;
    const next = original + follow;
    assert.deepStrictEqual(stream.write(follow), full.lexer(next));
    const revised = next.replace('上涨', '下跌');
    assert.deepStrictEqual(stream.update(revised), full.lexer(revised));
    assert.deepStrictEqual(
      stream.write('\n\n[id]: /later'),
      full.lexer(revised + '\n\n[id]: /later'),
    );
    assert.deepStrictEqual(before, full.lexer(original));
    replay([start, delta, follow, '\n\n[id]: /later']);
  }
  for (const [initial, delta] of [
    ['- [x] **Done** today', '\n'],
    ['- **Label** text ', '\n'],
    ['- **Label** text', ' \n'],
    ['- **Label** text', '\n\n  indented'],
    ['- **Label** text', '\n\n- next'],
    ['- **Label** text', '\n\n[label]: /url'],
    ['1. First\n\n2. **Next** row', '\n\nLast'],
  ] as const) {
    assert.ok(replay([initial, delta]).stats.lexCalls > 1, initial + delta);
    replay([initial, delta, ' text', '\n\nMore']);
  }
});
