// The lexer and the stream in Lean that is proved right get the same chunks. For each write Lean
// says how much text the cheapest of its paths gives to the block lexer. If the lexer gives less
// text to Marked than this, no theorem is about what it did.
//
// Usage: node test/stream-model.ts [seed] [streams per alphabet]
import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
import { cases } from '../fixtures/cases.ts';
import { alphabets } from './alphabets.ts';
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
    ...['~', '~~', '<b>', '\\', '!', 'http://a.b', '&amp;', 'é', '，'],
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
// Long documents. Lean takes minutes for these three, which have long lines with many delimiters.
const slow = /^(?:rich-long|cue-review|departure-board)$/;
for (const { id, chunks } of cases()) if (!slow.test(id)) streams.push(chunks);

const codes = (text: string) => text.split('').map((unit) => unit.charCodeAt(0));
const [names = '', ...answers] = await ask('StreamVectors', [
  tables(streams.map((chunks) => chunks.join(''))),
  ...streams.map((chunks) => chunks.map(codes)),
]);
assert.equal(answers.length, streams.length);

const escaped = (value: unknown) =>
  JSON.stringify(value).replace(
    /[^ -~]/g,
    (unit) => `\\u${unit.charCodeAt(0).toString(16).padStart(4, '0')}`,
  );
let writes = 0;
let same = 0;
const taken = new Map<string, number>();
for (const [i, chunks] of streams.entries()) {
  const lexer = createIncrementalLexer();
  let source = '';
  const cheapest = JSON.parse(answers[i] ?? '') as [path: string, units: number][];
  assert.equal(cheapest.length, chunks.length);
  for (const [j, [path, least]] of cheapest.entries()) {
    const chunk = chunks[j] ?? '';
    const before = lexer.stats.lexUnits;
    source += chunk;
    assert.deepStrictEqual(lexer.write(chunk), marked.lexer(source));
    const units = lexer.stats.lexUnits - before;
    assert.ok(units >= least, escaped({ chunks: chunks.slice(0, j + 1), units, path, least }));
    taken.set(path, (taken.get(path) ?? 0) + 1);
    if (units === least) same++;
    writes++;
  }
}
const unused = (JSON.parse(names) as string[]).filter((name) => !taken.has(name));
if (process.argv.length === 2) assert.deepStrictEqual(unused, [], 'No stream needs these paths.');
console.log(
  `In ${String(writes)} writes of ${String(streams.length)} streams the lexer gives no less text to ` +
    `Marked than the cheapest path that is proved in Lean, and ${String(same)} times as much.`,
);
