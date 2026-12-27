// Three rules used to keep finished text live although nothing later could change it:
// any "<a", any "]:", and any digit, "*", "-" or ">" after a list.
// The first group bounds the work. The others protect the cases where waiting is still required.
import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked } from 'marked';
import { describe, test } from 'vitest';

function everyPrefix(chunks: string[]) {
  const stream = createIncrementalLexer();
  const html = createIncrementalLexer();
  const parser = new Marked(html.extension);
  let text = '';
  for (const chunk of chunks) {
    text += chunk;
    assert.deepStrictEqual(stream.write(chunk), marked.lexer(text));
    assert.equal(parser.parse(text), marked.parse(text));
  }
  return stream.stats.lexUnits / text.length;
}

// Every two-way split and every single character, so no marker can hide inside one write.
function everySplit(text: string) {
  everyPrefix(Array.from(text));
  for (let i = 1; i < text.length; i++) everyPrefix([text.slice(0, i), text.slice(i)]);
}

const chunksOf = (text: string) => text.match(/[\s\S]{1,24}/g) ?? [];
const words = ['river', 'stone', 'quiet', 'lamp', 'garden', 'copper', 'winter', 'signal'];
const phrase = (i: number) =>
  `${String(words[i % 8])} ${String(words[(i * 3 + 1) % 8])} ${String(words[(i * 5 + 2) % 8])}`;
const repeat = (n: number, block: (i: number) => string) =>
  Array.from({ length: n }, (_, i) => block(i)).join('');
const prose = repeat(40, (i) => `The ${phrase(i)} stayed near the ${phrase(i + 3)}.\n\n`);

describe('finished blocks are not lexed again', () => {
  for (const [name, text] of [
    ['a list directly after an ATX heading', repeat(40, (i) => `### ${phrase(i)}\n- a\n- b\n\n`)],
    ['prose directly after a rule', repeat(40, (i) => `---\n${phrase(i)}\n\n`)],
    ['a closed anchor', `# Title <a href="https://a.b">c</a>\n\n${prose}`],
    [
      'a tag that only starts like an anchor',
      `Run \`go <action-id>\` or <abbr>x</abbr>.\n\n${prose}`,
    ],
    ['a code span with no possible label opener', `Use \`key]:\` here.\n\n${prose}`],
    ['a code span after a closed label', `See [guide](/url).\n\nUse \`key]:\` here.\n\n${prose}`],
    ['a link followed by a colon', `- Updated [[\`a1b2c3\`](https://a.b/c)]:\n  - d\n\n${prose}`],
    [
      'a dated heading after a list',
      repeat(30, (i) => `3.${String(i)}.0 2026-01-02\n===\n- ${phrase(i)}\n- b\n\n`),
    ],
    [
      'a bold line after a list',
      repeat(30, (i) => `**${phrase(i)}**\n- ${phrase(i + 1)}\n- b\n\n`),
    ],
  ] as const)
    test(name, () => {
      // Each used to reread the document on every write: 60 to 90 times its length.
      const reread = everyPrefix(chunksOf(text));
      assert.ok(reread < 5, `read ${reread.toFixed(1)} times`);
    });
});

describe('an open anchor still changes later blocks', () => {
  test('a closing tag in a link label restores the outer state', () => {
    everySplit('Text <a x> [x</a>](u)\n\nNext www.example.com');
    everySplit('Text <a x> ![x</a>](u)\n\nNext www.example.com');
    everySplit('Text <a x> [x</a>][r]\n\nNext www.example.com\n\n[r]: /url');
  });
  test('a late definition can hide the closing anchor in a reference link', () => {
    everyPrefix(['<a x>[</a>]()\n\nhttp://', 'a']);
    everyPrefix(['<a x>[</a>][r]\n\nhttp://a\n\n[r]', ': /url']);
    everySplit('<a x>[</a>][r]\n\nhttp://a\n\n[r]: /url');
  });
  test('a replaced blockquote can leave earlier inline jobs in the queue', () => {
    everySplit('> - `<a x>\nlazy`\n\nNext www.example.com');
    everySplit('- > - `<a x>\n  lazy`\n\nNext www.example.com');
  });
  test('it suppresses bare URLs until it is closed', () => {
    everySplit('a <a href="b">c\n\nhttps://d.e\n\nf</a> https://g.h\n\nhttps://i.j');
    everySplit('<a x>\n\nhttps://a.b\n\n<A y>c</A>\n\nhttps://d.e');
  });
  test('a link or a second tag decides the state a block leaves behind', () => {
    everySplit('<a b>c</a><a d>\n\nhttps://e.f\n\ng');
    everySplit('a <a b> [c](d)\n\nhttps://e.f\n\ng');
    everySplit('| a | b |\n|-|-|\n| <a c> | d |\n\nhttps://e.f\n\ng');
    everySplit('> <a b>\n> c\n\nhttps://d.e\n\nf');
  });
  test('it can open in one list item and close in another before a late definition', () => {
    everyPrefix(['- <a >c\n- [http://g</a>\n\ns', '\n\n[d]:m']);
    everyPrefix(['- <a >b\n- https://c.d [e]\n- </a> https://f.g\n\nh', '\n\n[e]: /i\n\nj']);
  });
});

describe('a list can still continue after a blank line', () => {
  for (const next of [
    '2. b',
    '2) b',
    '10. b',
    '123456789. b',
    '- b',
    '-\tb',
    '* b',
    '+ b',
    '  b',
    '-',
    '2',
  ])
    test(JSON.stringify(next), () => {
      everySplit(`- a\n\n${next}\n\nc`);
      everySplit(`1. a\n\n${next}\n\nc`);
    });
  test('text that only starts like a marker ends it', () => {
    for (const next of [
      '**b** c',
      '*b* c',
      '3.2 b',
      '2026 b',
      '--- b',
      '---',
      '> b',
      '1234567890. b',
      '- - -b',
      '* * *b',
      '- - - ',
    ])
      everySplit(`- a\n\n${next}\n\nc`);
  });
});

describe('a real definition still rebinds earlier text', () => {
  test('in every container that can hold one', () => {
    for (const definition of [
      '[a]: /b',
      '   [a]: /b',
      '> [a]: /b',
      '- [a]: /b',
      '- c\n\n  [a]: /b',
      '1. [a]: /b',
      '2) > - [a]: /b',
    ])
      everySplit(`See [a].\n\n${definition}\n\nEnd [a]`);
  });
  test('with escapes, a blank line in the label or a split marker', () => {
    everySplit('See [a\\]] and [b\\[].\n\n[a\\]]: /c\n[b\\[]: /d\n\nEnd');
    everySplit('[a\n\nb]: /c\n\n[a b]');
    everyPrefix(['See [a].\n\n[a]', ': /b', '\n\nEnd [a]']);
    everyPrefix(['See [a].\n\n[c](d)]: x\n\n[a', ']', ': /b\n\nEnd [a]']);
  });
  test('a previously closed label rules out recovery on a split marker', () => {
    const stream = createIncrementalLexer();
    const first = 'See [guide](/url).\n\nUse `key]';
    // Stop before a second word can independently rule out the destination.
    const next = ':`';
    everyPrefix([first, ':` here.']);
    stream.write(first);
    assert.deepStrictEqual(stream.write(next), marked.lexer(first + next));
    assert.equal(stream.stats.fallback, 0);
  });
  test('a marker can cross a gap or follow an unrelated marker in the same write', () => {
    everyPrefix(['[a\\]\n\nb]', ': /url']);
    everyPrefix(['[a\n\nb]', ': /url']);
    everyPrefix(['[open]\n\n[open]', ': /url']);
    everyPrefix(['See `key]', ':`\n\n[x]: /url\n\n[x]']);
    everySplit('[old]\r\n\r\n[new\r\n\r\nname]: /url');
    const stream = createIncrementalLexer();
    stream.write('See `key]');
    everyPrefix(['See `key]', ':` then [unrelated]']);
    const input = ':` [unrelated]';
    assert.deepStrictEqual(stream.write(input), marked.lexer('See `key]:` [unrelated]'));
    assert.equal(stream.stats.fallback, 0);
  });
  test('when a later quote or parenthesis closes its title', () => {
    everySplit('See [a].\n\n[a]: /b "c\n\nd" e\n\nf');
    everySplit('See [a].\n\n[a]: /b "c\n\nd"\n\ne');
    everySplit('See [a].\n\n[a]: /b (c\n\nd)\n\ne');
    everySplit('- [a]: /b "c\n\n  d"\n\ne [a]');
  });
  test('after text that only looked like one', () => {
    everySplit('- x [[`a`](/b)]:\n  - c [d]\n\n`e[f]:` g\n\n[d]: /h\n\n[d]');
  });
});

describe('completed definitions keep their source and first binding', () => {
  test('an open destination can still become a table', () => {
    everyPrefix(['See [x] [y]\n\n[', 'x]: /u\n[y]: /b', ' | c\n-|-', '\nrow|cell']);
    everyPrefix(['[x]: /u\n[y]: /b', ' | c\n-|-', '\n\nSee [y]']);
  });
  test('a later quote can absorb the proposed next definition', () => {
    everyPrefix(['[x]: <x> "b>\n[y]: /a', '"', '\n\nSee [x] [y]']);
    everyPrefix(['[x]: /u "q\\"\n[y]: /a', '"', '\n\nSee [x] [y]']);
    everyPrefix(['[x]: /u\n"unfinished\n[y]: /a', '"', '\n\nSee [x] [y]']);
  });
  test('the first normalized tag wins across successive cuts', () => {
    everyPrefix(['[X]: /a\n[x]: /b\n[y]: /u', 'rl\n[Z]', ': /z', '\n\nRead [x] [y] [z]']);
    everyPrefix(['[X]: /a\n[x]: /b', '\n[x]: /c\n[z]: /v', 'x\n\n[x] [z]']);
  });
  test('only the final definition remains live', () => {
    const stream = createIncrementalLexer();
    let source = '';
    for (let i = 0; i < 48; i++) {
      const line = `[key ${String(i)}]: /page/${String(i)} "Chapter ${String(i)}"\n`;
      source += line;
      const before = stream.stats.lexUnits;
      const previous = stream.end();
      const current = stream.write(line);
      assert.deepStrictEqual(current, marked.lexer(source));
      assert.ok(stream.stats.lexUnits - before <= line.length * 2);
      if (i > 1) assert.equal(current[i - 2], previous[i - 2]);
    }
  });
});
