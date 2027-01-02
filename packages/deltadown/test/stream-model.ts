// The lexer and the stream in Lean that is proved right get the same calls. For each call Lean says
// how much text the cheapest of its paths gives to the block lexer. If the lexer gives less text to
// Marked than this, no theorem is about what it did.
//
// Usage: node test/stream-model.ts [seed] [streams per alphabet]
import assert from 'node:assert/strict';
import { marked } from 'marked';
import { cases } from '../fixtures/cases.ts';
import { alphabets } from './alphabets.ts';
import { engines } from './engines.ts';
import { ask } from './lean.ts';
import { tables } from './unicode.ts';

/** Text as in an answer, and containers in each other. */
const words: Record<string, string[]> = {
  answer: [
    ...['# Title', '\n\n', '\n\n', '\n', 'Some words', ' and **bold**', ' `code` ', '- item'],
    ...['\n- item', '\n- [ ] task', '\n- [x] done', '\n  more', '> quote', '\n> ', '```js\n'],
    ...['let x = 1;\n', '```', '\n```\n', '| a | b |\n', '|---|---|\n', '| 1 | 2 |\n', '| 3'],
    ...[' | 4 |', '1. one', '\n2. two', '   ', ' *em* ', '[link](/url)', '\n---\n', '<div>\n'],
    ...['</div>', '.', ', ', 'A'],
  ],
  nested: [
    ...['- a', '\n- b', '\n  - c', '\n    - d', '\n    e', '\n\n  f', '\n  > g', '\n> ', '> h'],
    ...['\n> - i', '\n>   j', '\n\n', '\n', 'k', ' l', '\n  ```\n', '\n  x', '\n  ```'],
    ...['\n- [ ] m', '\n  |n|o|', '\n  |-|-|', '\n  |p|q|', '**r**'],
  ],
  prose: [
    ...['Word', ' word', '\nline', '*', '**', '_', '`', '[', ']', '(u)', '.', ' ', '\n\n', 'x'],
    ...['~', '~~', '<b>', '\\', '!', 'http://a.b', '&amp;', 'é', '，', '\u2028', '\u0001'],
  ],
  // White space that is not like the others, below a fence and in an item.
  spaces: [
    ...['```\na\n', '```', '```\n', '\n', '\n\n', ' ', ' \n', '  ', '    ', '\t', '\f', '\u2028'],
    ...['- a', '\n- b', '\n  ', 'x', '|-|', '|c|', '\n  |d|\n  |-|\n', '\n  -', '# e\n'],
  ],
  // A label can be open at the end of a block. It can only end in the next one if no other text
  // stands before it on its line, and if there is no word behind the destination.
  openLabels: [
    ...['[a\n\n', 'x [a\n\n', '- [a\n\n', '> [a\n\n', '# [a\n', '[', '[a', ']', '\\[', '\\]\n\n'],
    ...['b]: c', '- b]: c', '> b]: c\n', '1. b]: c', '| b]: | c |\n|---|---|\n| 1 |', 'b]: c d'],
    ...['```\nb]: c', ']: c', ':', 'd', ' ', '\n', '\n\n', '\n- ', '[a]', '[a](u)', ' "t"', '<e>'],
  ],
  edits: [
    ...[
      '- a',
      '- a\n- b',
      '\n- b',
      '\n- b',
      '\n- cd',
      '\n- cd',
      '\n  e',
      '\n* f',
      '\n1. g',
      ' h',
      'i',
    ],
    ...['**j**', '\n\n', '\n\n', '\n', 'K\n\n', '# L\n\n', '|m', '> n', '- [ ] o', '\n- [x] p'],
  ],
  ...alphabets,
};

/** Blocks for documents with blank lines between them. */
const blocks = [
  ...['# A *short* title', '## Plain title', '---', 'Some words.', 'See [a] and **b**, `c`\nor d.'],
  ...[
    'snake_case, a/b & ~c',
    '[a]: /u',
    'Not <b>html</b>, but text',
    '|one line',
    'x\n===',
    '<a>',
    '</a>',
  ],
  ...['```js\nlet x = 1;\n```', '~~~\na\n\n- b\n~~~', '````\n```\n````', '<div>\nx\n</div>'],
  ...['<pre>\nx\n\ny\n</pre>', '|a|b|\n|-|-|\n|1|2|\n|3|4|', 'a | b\n- | -\n1 | 2\nc', '|a|\n|-|'],
  ...['- a\n- b\n  c', '- a\n\n- b\n\n  c', '1. a\n2. b', '- a\n  - b\n    - c\n  - d\n- e'],
  ...[
    '- [ ] a\n- [x] b',
    '- [x] **a**\n\n- [ ] b',
    '* ```\n  a\n  ```\n* b',
    '+ \n\n  a',
    '- |a|\n  |-|\n  |b|',
  ],
  ...['> a\n> b', '> - a\n> - b\n>\n> c', '>> a\n> b', '> ```\n> a\n> ```'],
];

const labels = ['[a]: /u', '[a]', '# [b]', '<a>x</a>', '<a>[a]</a>', 'Word', '- [a]', '[b]: /v'];

const [seed = 1, count = 300] = process.argv.slice(2).map(Number);
let state = seed;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
const pick = (pieces: string[], most: number) =>
  Array.from({ length: 1 + random(most) }, () => pieces[random(pieces.length)] ?? '');
/** The same text in pieces of this size. */
const split = (text: string, size: number) =>
  Array.from({ length: Math.ceil(text.length / size) }, (_, i) =>
    text.slice(i * size, (i + 1) * size),
  );
const streams = Object.values(words).flatMap((pieces) =>
  Array.from({ length: count }, () => {
    const parts = pick(pieces, 14);
    return random(2) ? parts : split(parts.join(''), 1 + random(4));
  }),
);
// Documents of whole blocks. Some have definitions, and some start with one.
for (let i = 0; i < 10 * count; i++) {
  const parts = pick(i % 3 ? blocks : i % 2 ? labels : [...blocks, ...labels, ...labels], 4);
  const document = (i % 5 ? '' : '[a]: /u\n\n') + parts.join(random(4) ? '\n\n' : '\n');
  streams.push(split(document, 1 + random(20)));
}
// Items that need more for the lookahead than what each of them has for itself. Then Marked reads
// the whole text, and so does the next write. A `1` is text, but `1.` is an item.
for (let i = 0; i < count; i++) {
  const parts = Array.from({ length: 1 + random(4) }, () =>
    random(2)
      ? (blocks[random(blocks.length)] ?? '')
      : `${'- '.repeat(random(40))}1.\n${random(2) ? 'lazy' : '1. next'}`,
  );
  streams.push(split(parts.join('\n\n'), 1 + random(20)));
}
// An underline can make a heading of all lines above it, up to a block that closes their text.
const closers = [
  '> c\n>\n',
  ' \n',
  '***\n',
  '<!-- c -->\n',
  '<pre>c</pre>\n',
  '- |c\n',
  '01. |c\n',
];
const others = ['', '    c\n', '<SCRIPT></SCRIPT>\n', '+\n', '+\n  c\n', '3) c\n', '3) c  \n'];
for (const above of ['a\n', 'a\n2. b|c\n-|-|-\n'])
  for (const between of [...closers, ...others])
    for (const below of ['- d\n', '- |d\n', '4. d\n', 'd\n', '  d\n', 'd\n \n'])
      for (const next of ['5) e\n', '|e|\n|-|\n'])
        streams.push([above + between, below, next, 'f\n', '===\n']);
streams.push(
  // The end of a table below a blank line, and a word after it.
  ['\n|a|b|\n|-|-|\n|1|2|', '\n\nx y'],
  // Labels that are open at the cut, but no definition ends after it.
  ['x [a\n\n- b]: c', 'd'],
  ['[\n- d', ']: c d', 'e'],
  ['\\]\n\nb', ']: c', 'd'],
  // Here the lexer has to look at the last bracket before the cut.
  ['x [\n\n', 'a', ']: /u'],
  ['[l', '\r\na', '\u2028 b', '\r\n', '-', ' ', ']', ':', ' ', '/'],
  // A space below a fence, a form feed before a table, and a separator behind a control character.
  ['```\na\n', '```\n\n \nx'],
  ['- a\n  \f|-|\n  -\tb', '\n      c'],
  // With a tab in the item, only a line like a row of a table stops the fast path.
  ['- a\tb\n  12:30', '\n  c', '\n  d'],
  ['- a\tb\n  12\u00a0: 30', '\n  c', '\n  d'],
  ['- a\tb\n  12\u00a0:', '\n  c', '\n  d'],
  ['\u0001*q* a\u2028', ' b'],
);
// Long documents. Lean takes minutes for these three, which have long lines with many delimiters.
const slow = /^(?:rich-long|cue-review|departure-board)$/;
for (const { id, chunks } of cases()) if (!slow.test(id)) streams.push(chunks);

/** More text, or the complete text if `whole` is true. */
type Call = [whole: boolean, text: string];
/** Some of these chunks replace the end of the text, or all of it. */
function edits(chunks: string[]): Call[] {
  let source = '';
  return chunks.map((chunk) => {
    const whole = random(3) === 0;
    const kept = random(8) ? Math.max(0, source.length - random(9)) : 0;
    source = (whole ? source.slice(0, kept) : source) + (random(8) ? chunk : '');
    return [whole, whole ? source : chunk];
  });
}
const calls = streams.map((chunks) => chunks.map((chunk): Call => [false, chunk]));
for (const pieces of Object.values(words))
  for (let i = 0; i < count; i++) calls.push(edits(pick(pieces, 14)));
for (let i = 0; i < 5 * count; i++) calls.push(edits(pick(words.edits ?? [], 14)));

const codes = (text: string) => text.split('').map((unit) => unit.charCodeAt(0));
const [names = '', ...answers] = await ask('StreamVectors', [
  tables(calls.map((stream) => stream.map(([, text]) => text).join(''))),
  ...calls.map((stream) => stream.map(([whole, text]) => [whole, codes(text)])),
]);
assert.equal(answers.length, calls.length);

const escaped = (value: unknown) =>
  JSON.stringify(value).replace(
    /[^ -~]/g,
    (unit) => `\\u${unit.charCodeAt(0).toString(16).padStart(4, '0')}`,
  );
const same = { fast: 0, small: 0, both: 0 };
const taken = new Map<string, number>();
let replaced = 0;
for (const [i, stream] of calls.entries()) {
  const cheapest = JSON.parse(answers[i] ?? '') as [path: string, units: number][];
  assert.equal(cheapest.length, stream.length);
  const streams = engines(random(stream.length));
  let source = '';
  for (const [j, [path, least]] of cheapest.entries()) {
    const [whole, text] = stream[j] ?? [false, ''];
    const old = source;
    source = whole ? text : old + text;
    const other = !source.startsWith(old);
    const expected = marked.lexer(source);
    for (const name of ['fast', 'small', 'both'] as const) {
      const lexer = streams[name]();
      const before = { ...lexer.stats() };
      assert.deepStrictEqual(whole ? lexer.update(text) : lexer.write(text), expected);
      // The stream counts from the start if no part of the old text can stay.
      const { writes, lexUnits } = lexer.stats();
      const units = lexUnits - (other && writes <= before.writes ? 0 : before.lexUnits);
      const context = { name, calls: stream.slice(0, j + 1), units, path, least };
      assert.ok(units >= least, escaped(context));
      if (units === least) same[name]++;
    }
    taken.set(path, (taken.get(path) ?? 0) + 1);
    if (other) replaced++;
  }
}
const unused = (JSON.parse(names) as string[]).filter((name) => !taken.has(name));
if (process.argv.length === 2) {
  assert.deepStrictEqual(unused, [], 'No stream needs these paths.');
  // Nobody has proved how much text each path gives to Marked. If Lean said too little, the lexer
  // could do less than any path and pass, but then it would also do as much as a path less often.
  // Some paths are seldom the cheapest, so an error in one of them changes these numbers by few.
  assert.deepStrictEqual(same, { fast: 127_048, small: 85_306, both: 109_562 });
}
console.log(
  `In ${String(calls.flat().length)} calls of ${String(calls.length)} streams, ${String(replaced)} of ` +
    `which replace old text, the lexer gives no less text to Marked than the cheapest path that is ` +
    `proved in Lean, and ${String(same.fast)} times as much. The stream that a browser starts with ` +
    `gives ${String(same.small)} times as much, and never less.`,
);
