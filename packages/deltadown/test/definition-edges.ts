// node test/definition-edges.ts
import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';

let streams = 0;
let prefixes = 0;

function replay(chunks: string[]) {
  const stream = createIncrementalLexer();
  const renderer = createIncrementalLexer();
  const parser = new Marked(renderer.extension);
  const history: { actual: TokensList; rendered: TokensList; expected: TokensList }[] = [];
  let input = '';
  try {
    for (const chunk of chunks) {
      input += chunk;
      const expected = marked.lexer(input);
      const actual = stream.write(chunk);
      assert.deepStrictEqual(actual, expected);
      assert.equal(parser.parse(input), marked.parse(input));
      const rendered = renderer.end();
      assert.deepStrictEqual(rendered, expected);
      history.push({ actual, rendered, expected });
      prefixes++;
    }
    stream.reset();
    renderer.reset();
    for (const { actual, rendered, expected } of history) {
      assert.deepStrictEqual(actual, expected);
      assert.deepStrictEqual(rendered, expected);
    }
    streams++;
  } catch (error) {
    console.error(JSON.stringify({ input, chunks, stats: stream.stats }));
    throw error;
  }
}

// Definitions may change inline parsing in several different containers at once.
const table = '[x] | **[y]**\n---|---\n[a][x] | ![b][y]\n`[x]` | [x][]';
const blocks = [
  '',
  '\n\n',
  'Plain text with no references.',
  'Read [X], [x][], [**b**][x], ![a][x], ![x] and [y].',
  'A [first\nsecond][X] with [z] and **[x]**',
  'Before \\[x] and `[x]`, [![img][x]][y] and [x](/inline)',
  '## See [x] and [y] ##\n\nMore [x]\n===',
  '> Text [x]\n> > Nested [y]\n> > [x]\n> end',
  '1. [x]word\n2. start [x]\n   - nested [y]',
  '- outer [x]\n\n  inner [y]\n\n- **[x]**',
  '- [x] done [y]\n- [ ] also [x]',
  '> **[x]**\n>\n> - [link][y]\n> - ![x]',
  table,
  `> ${table.replaceAll('\n', '\n> ')}`,
  '```md\n[x]\n```\n\n    [y]\n\nText [x]',
  'See <a href="z">[x] www.example.org\n\n[y] before </a> www.example.org',
  '[x] in <code>& [y]\n\n[x] next',
  '[x]: /first\n\nFirst [x] next [y]',
  '> [x]: /quoted\n\nAgain [x] and [y]',
  'Intro [x]\n\n[y]: /early\n\n## End [y]',
];
for (const block of blocks) {
  const prefix = `${block}\n\n`;
  replay([`${prefix}[x]`, ': /x\n\nAfter [x] [y]\n\n[y]', ': /y', '\n\nEnd [x] [y]']);
  replay([`${prefix}[`, 'x]: /first\n[x]: /duplicate\n\n# See [x]', ' and ![x]']);
  replay([`${prefix}[x]`, ': /x\n\n', table, '\n[a][x] | [y]', '\n\n[y]: /late']);
  for (const parts of [
    ['[x]', ': /x', 'more', ' "title"'],
    ['[x', ']:', ' /x', '\n[y]: /y'],
    ['[X]', ': </first>\n[x]: /second\n\n[y]: /third'],
    ['[x]', ': /x', '\n"line one\n\nstill', ' inside"'],
    ['[x]', ': /x', ' bad title', '\n\n[x]: /valid'],
    ['[x]', ':', '\n  /target', '\n  (caption)'],
    ['[x]', ': /x\n\nMore [y]\n\n[y]', ': /late'],
    ['[x]', ': /x\r', '\n\r', '\n[x] | [y]\n---|---\n[x] | [y]'],
    ['[x]', ': /x\n\n', '> [y]: /nested'],
  ]) {
    replay([prefix, ...parts, '\n\nAfter [x] and [y]', '\n\n[y]: /last', '\n\n![x] [y]']);
  }
}

// A label or title may reach back across an apparent block boundary.
replay(['[a b]\n\n[a\n\nb]', ': /new', '\n\n[a b]']);
replay(['[x]\n\n[x]: /first "open\n\n[y]', ': /second', '"', '\n\n[x] [y]']);
replay(['[x]\n\n[x]', ': <u> "v>\n\nmore', '"', '\n\n[x]']);
replay(['[a b]\n\n[a', '\n  b]', ': /late', '\n\n[a b]']);
replay(['[constructor] [__proto__]\n\n[constructor]', ': /c', '\n[__proto__]: /p']);

// A completed definition can survive a rewrite of the next one. Split
// every code unit, including the LF, the next opener, and the title.
for (const prior of ['', 'Read [a] and [b].\n\n', `${table}\n\n`, '[a]: /first\n\n']) {
  for (const sep of ['\n', '\r\n', '\r']) {
    for (const indent of ['', ' ', '  ', '   ', '\t']) {
      for (const line of [
        '[A]: /a\n[b]: /b | c\n-|-',
        '[a]: /a "title"\n[A]: /next\n[b]: /other',
        '[a]: <x> "b>\n[b]: /a"',
        '[a]: /u "q\\"\n[b]: /a"',
        '[constructor]: /x\n[__proto__]: /y\n[a]: /z',
        '[Straße]: /x\n[STRASSE]: /y\n[ſ]: /z',
        '[a]: /x\n[b]: /y\n"unfinished\n\n[c]: /z"',
      ]) {
        const input = line.replaceAll('\n[', `\n${indent}[`).replaceAll('\n', sep);
        replay([
          prior,
          ...Array.from(input),
          '\n\nRead [a] [b] [strasse] [S] [constructor] [__proto__]',
        ]);
      }
    }
  }
}
console.log(JSON.stringify({ streams, prefixes }));
