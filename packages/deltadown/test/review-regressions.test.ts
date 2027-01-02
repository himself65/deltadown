// Regression tests from a review of deltadown against stock Marked 18.4.5.
// The tests in finding 4 each protect a guard: they fail when that guard is removed.
import assert from 'node:assert/strict';
import { setFlagsFromString } from 'node:v8';
import { runInNewContext } from 'node:vm';
import { createIncrementalLexer, createMarkdownExtension, type MarkdownOptions } from 'deltadown';
import { Lexer, Marked, type MarkedExtension, marked } from 'marked';
import { describe, test } from 'vitest';
import { tokenAt } from './tokens.ts';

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
  return stream.stats;
}

function failOnce(run: () => unknown) {
  const { lex, inlineTokens } = Lexer.prototype;
  const fail = () => {
    throw new RangeError('stack');
  };
  Object.assign(Lexer.prototype, { lex: fail, inlineTokens: fail });
  try {
    assert.throws(run, RangeError);
  } finally {
    Object.assign(Lexer.prototype, { lex, inlineTokens });
  }
}

const sentence = (i: number) => `Item ${String(i)} crosses the river just before dawn`;
const repeat = (n: number, line: (i: number) => string) =>
  Array.from({ length: n }, (_, i) => line(i));

describe('finding 1: a write that throws must not lose its chunk', () => {
  test('the next write, an empty write and a repeated parse all include it', () => {
    // The tag makes every version hand this chunk to Marked.
    const lost = '\n\nKept <b>this</b>';
    const next = createIncrementalLexer();
    next.write('abc');
    failOnce(() => next.write(lost));
    assert.deepStrictEqual(next.write(' text'), marked.lexer(`abc${lost} text`));

    const empty = createIncrementalLexer();
    empty.write('abc');
    failOnce(() => empty.write(lost));
    assert.deepStrictEqual(empty.write(''), marked.lexer(`abc${lost}`));

    const parser = new Marked(createIncrementalLexer().extension);
    void parser.parse('abc');
    failOnce(() => parser.parse(`abc${lost}`));
    assert.equal(parser.parse(`abc${lost}`), marked.parse(`abc${lost}`));
  });

  test('content alone can trigger it, and silent mode hides it', { timeout: 30_000 }, () => {
    // Emphasis nested too deeply for the stack. Closing the link turns it into a plain URL,
    // so stock Marked recovers on the next prefix.
    const nested = (n: number) => `${'*a.'.repeat(n)}x${'.a*'.repeat(n)}`;
    let depth = 1000;
    for (;;) {
      try {
        marked.lexer(nested(depth));
        depth = Math.ceil(depth * 1.5);
      } catch {
        break;
      }
    }
    const parser = new Marked(createIncrementalLexer().extension, { silent: true });
    const stock = new Marked({ silent: true });
    let text = '';
    for (const chunk of ['abc', ` [x](${nested(Math.ceil(depth * 1.3))}`, ')', ' end']) {
      text += chunk;
      const actual = parser.parse(text, { async: false });
      assert.ok(
        actual === stock.parse(text, { async: false }),
        `after "${chunk.slice(0, 9)}": ${actual}`,
      );
    }
  });

  test('a successful retry resumes open-table row reuse on the very next write', () => {
    const header = '|one|two|\n|-|-|\n|x|z|\n';
    const stream = createIncrementalLexer();
    failOnce(() => stream.write(header));
    const before = stream.write('');
    const first = tokenAt(before, 0, 'table');
    const full = stream.stats.full;
    const after = stream.write('|foo|bar|\n');
    assert.deepStrictEqual(after, marked.lexer(`${header}|foo|bar|\n`));
    assert.deepStrictEqual(before, marked.lexer(header));
    assert.equal(stream.stats.full, full);
    assert.equal(stream.stats.tables, 1);
    const next = tokenAt(after, 0, 'table');
    assert.equal(next.rows[0], first.rows[0]);
  });

  // The block that is already on screen closes in the write that fails.
  for (const [name, shown, failing] of [
    ['paragraph', 'First.\n\nSecond.', '\n\nThird <b>one</b>'],
    ['code block', '```js\nconst a = 1;', '\n```\n\nSee <b>this</b>'],
  ] as const) {
    test(`a ${name} shown before the failure is still there afterwards`, () => {
      const stream = createIncrementalLexer();
      stream.write(shown);
      failOnce(() => stream.write(failing));
      assert.deepStrictEqual(
        stream.write(' and *more*'),
        marked.lexer(`${shown}${failing} and *more*`),
      );
    });
  }
});

describe('finding 2: the latest result holds memory in proportion to the text', () => {
  setFlagsFromString('--expose-gc');
  const gc = runInNewContext('gc') as () => void;
  const held = (api: 'write' | 'parse', lines: string[]) => {
    const stream = createIncrementalLexer();
    const parser = new Marked(stream.extension);
    let text = '';
    let latest: unknown;
    gc();
    const before = process.memoryUsage().heapUsed;
    for (const line of lines) {
      text += line;
      latest = api === 'write' ? stream.write(line) : parser.parse(text);
    }
    gc();
    const bytes = process.memoryUsage().heapUsed - before;
    assert.ok(latest && stream.end());
    return bytes / 2 ** 20;
  };
  const inputs: [
    name: string,
    api: 'write' | 'parse',
    head: string,
    line: (i: number) => string,
  ][] = [
    ['a list through write()', 'write', '', (i) => `- ${sentence(i)}\n`],
    ['a task list through write()', 'write', '', (i) => `- [ ] ${sentence(i)}\n`],
    ['a loose task list through write()', 'write', '', (i) => `- [ ] ${sentence(i)}\n\n`],
    [
      'a run of links through write()',
      'write',
      '',
      (i) => `[${sentence(i)}](https://a.b/${String(i)})\n`,
    ],
    ['text after an inline <', 'write', 'Use `Vec<T>`.\n\n', (i) => `${sentence(i)}, **ok**.\n\n`],
    [
      'a table through parse()',
      'parse',
      '|a|b|\n|-|-|\n',
      (i) => `|${sentence(i)}|${String(i)}|\n`,
    ],
    [
      'a code fence through parse()',
      'parse',
      '```js\n',
      (i) => `call(${String(i)}, "${sentence(i)}");\n`,
    ],
  ];
  for (const [name, api, head, line] of inputs) {
    test(name, { timeout: 30_000 }, () => {
      held(api, [head, ...repeat(20, line)]);
      const lines = [head, ...repeat(800, line)];
      const mib = held(api, lines);
      const kb = lines.join('').length / 1024;
      assert.ok(mib < 5, `${mib.toFixed(1)} MiB held for ${kb.toFixed(0)} KB of text`);
    });
  }
});

describe('finding 3: one marker must not make every later write start over', () => {
  const body = repeat(60, (i) => `${sentence(i)}, and **then** it rests.\n\n`);
  for (const [name, start] of Object.entries({
    'a generic type in a code span': 'Use `Vec<T>` here.\n\n',
    'an autolink': 'See <https://example.com/a>.\n\n',
    'a comparison': 'This holds while n < 10.\n\n',
    'a paragraph ending with a closed link': 'See <A href="/">more</a>\n\n',
    'an index signature inside a nested fenced block':
      '- outer\n  - inner\n\n    ~~~ts\n    type M = { [key: string]: number };\n    ~~~\n\n',
    'an index signature in a finished code block':
      '```ts\ntype M = { [key: string]: number };\n```\n\n',
    'a slice in a finished code block': '```py\nfor x in xs[1:]:\n    f(x[0])\n```\n\n',
  })) {
    test(name, () => {
      const stream = createIncrementalLexer();
      let text = '';
      for (const chunk of [start, ...body]) {
        text += chunk;
        assert.deepStrictEqual(stream.write(chunk), marked.lexer(text));
      }
      const { lexUnits } = stream.stats;
      assert.ok(
        lexUnits < 6 * text.length,
        `read ${(lexUnits / text.length).toFixed(1)}x the text`,
      );
    });
  }
});

describe('finding 4: guards that no other suite covers', () => {
  // src/inline.ts
  test('open <code> state reaches the following text', () => {
    everyPrefix(['a <code> ', 'b']);
  });
  test('markup inside a link label', () => {
    everyPrefix(['a [<code>](b) ', 'c']);
  });
  test('a comment holding > and a backtick', () => {
    everyPrefix(['a <!-- > ` --> *b* ', '`']);
  });
  test('emphasis inside an unfinished link target', () => {
    everyPrefix(['a [b](**c** ', ')']);
  });
  test('a later domain absorbs apparent emphasis', () => {
    everyPrefix(['._a_.', 'y@x.io']);
  });
  // src/list.ts
  test('an open <a > in an earlier sibling', () => {
    everyPrefix(['- <a >b\n- www.', 'c']);
  });
  test('a definition after a sibling changes a retained link', () => {
    everyPrefix(['Intro\n\n- [id]\n- peer', '\n\n[id]: /new']);
  });
  test('an earlier gap promotes only direct text children', () => {
    everyPrefix(['- first\n\n- **second**\n  - nested', ' with [more](/page)', '\n- third']);
  });
  test('a new blank changes earlier items as well', () => {
    everyPrefix(['- first\n- **second**', '\n\n- third']);
  });
  // src/boundaries.ts
  test('an earlier anchor is still open after a code span', () => {
    everyPrefix(['See <a href="/">`</a>`\n\nwww.', 'example.org']);
  });
  test('a title crossing a blank line and a quote marker', () => {
    everyPrefix(['[a]:> "\n\n>', '"']);
  });
  // Keep these two in mind when fixing finding 3. A later quote or parenthesis can still turn
  // a finished code block into part of a definition.
  test('a label that opens before a finished code block', () => {
    everyPrefix(['[x\n\n```\na]: /u "t\n```\n\nb', '"']);
  });
  test('the same with an escaped bracket inside the code', () => {
    everyPrefix(['[x\n\n```\n\\[a]: /u "t\n```\n\nb', '"']);
  });
  // src/render.ts
  test('a table row that turns into a fence', () => {
    everyPrefix(['a|b\n-|-\n1|2\n~~', '~']);
  });
  test('two code blocks do not share escaped text', () => {
    everyPrefix(['```\na', '\n```\n\n```\n', 'b']);
  });
  test('a finished code block before an open one', () => {
    everyPrefix(['```\na\n```\n\n```\nb']);
  });

  // src/hook.ts
  const settings: Record<string, MarkedExtension> = {
    tokenizer: {
      tokenizer: {
        codespan(src) {
          const match = /^`([^`]+)`/.exec(src);
          return match ? { type: 'codespan', raw: match[0], text: 'custom' } : false;
        },
      },
    },
    extensions: {
      extensions: [
        {
          name: 'smile',
          level: 'inline',
          start: (src) => src.indexOf(':)'),
          tokenizer: (src) => (src.startsWith(':)') ? { type: 'smile', raw: ':)' } : undefined),
          renderer: () => '<img alt="smile">',
        },
      ],
    },
    emStrongMask: { hooks: { emStrongMask: (src) => src.replaceAll('*', 'x') } },
  };
  for (const [name, extra] of Object.entries(settings)) {
    test(`custom ${name} uses stock Marked`, () => {
      const stream = createIncrementalLexer();
      const parser = new Marked(stream.extension, extra);
      const stock = new Marked(extra);
      for (const text of ['`a` :) *b', '`a` :) *b* c'])
        assert.equal(parser.parse(text), stock.parse(text));
      assert.equal(stream.stats.writes, 0);
    });
  }
});

// Loosening any of these guards by hand gave wrong tokens, and no other test noticed.
describe('guards that the proofs assume', () => {
  // src/boundaries.ts
  test('a bullet with only delimiters does not end the item above', () => {
    everyPrefix(['*\n* **', '猫']);
  });
  test('a bare bullet does not end the text above', () => {
    everyPrefix(['* x\n  *', '`']);
  });
  // The paragraph ends at the two lines like a table, but a late underline takes all lines.
  test('a list can become part of a heading that starts above it', () => {
    for (const marker of ['2.', '03.']) {
      const text = `a\n${marker} b|c\n-|-|-\n3) d\n===\n`;
      everyPrefix([text.slice(0, -4), '===\n']);
      everyPrefix(text.split(''));
    }
  });
  test('only the first two lines like a table count in such a heading', () => {
    const text = 'a\n+\n|-|-|\nb\n|c|\n|-|\n===\n';
    everyPrefix([text.slice(0, -4), '===\n']);
    everyPrefix(text.split(''));
  });
  test('such a heading can stand in a list item', () => {
    const text = '- a\n  |b|c|\n  |-|\n  |d|\n  |-|\n  2. e\n  3) f\n  ===\n';
    everyPrefix([text.slice(0, -7), '\n  ===\n']);
    everyPrefix(text.split(''));
  });
  // The Setext rule passes over all of these. White space can end a list, but it is no blank line.
  test('some blocks leave the text above open for such a heading', () => {
    const numbers = '2. e\n5) f\n';
    const table = 'e\n|f|\n|-|\n';
    for (const above of ['a\n2. b|c\n-|-|-\n', 'a\nb|c\n-|-|-\n|d|\n|-|\n'])
      for (const [between, below] of [
        ['3) d  \n', '4. e\n5) f\n'],
        ['3) d\t\n', table],
        ['3) d\n', numbers],
        ['<SCRIPT></SCRIPT>\n', numbers],
        ['<SCRIPT></SCRIPT>\n', table],
        ['    code\n', numbers],
        ['    code\n', table],
        ['+\n  d\n', numbers],
        ['+\n  d\n', table],
        ['0. d\n', table],
      ]) {
        const text = `${above}${between ?? ''}${below ?? ''}===\n`;
        assert.deepEqual(
          marked.lexer(text).map(({ type }) => type),
          ['heading'],
          text,
        );
        everyPrefix([text.slice(0, -4), '===\n']);
        everyPrefix(text.split(''));
        const item = `- ${text.slice(0, -1).replaceAll('\n', '\n  ')}\n`;
        everyPrefix([item.slice(0, -6), '  ===\n']);
        everyPrefix(item.split(''));
      }
  });
  // src/inline.ts
  test('a link around an empty image waits for more text', () => {
    everyPrefix(['\n\n[![]()]()e']);
  });
  // src/item-body.ts
  test('a task marker with a capital X can still change', () => {
    everyPrefix(['* [X]', ' w']);
  });
  test('one line break between nested items is not a gap', () => {
    everyPrefix(['1. b\n   2) \n   _', '\n\n   |']);
  });
  // src/literals.ts
  test('a line of spaces after a raw HTML opener counts as blank', () => {
    everyPrefix(['<script\n', ' ', '\n']);
  });
});

describe('a raw HTML block ends at the end tag of any raw element', () => {
  const names = ['script', 'pre', 'style', 'textarea'];
  for (const open of names) {
    test(`<${open}>`, () => {
      for (const name of names) {
        for (const close of [`</${name}>`, `</${name.toUpperCase()}>`]) {
          const chunks = [`<${open}>\nx\n`, 'y\n', `${close}\n`, 'after **b**'];
          assert.ok(everyPrefix(chunks).literals > 0);
          // One character at a time also splits the end tag at every position.
          assert.ok(everyPrefix(chunks.join('').split('')).literals > 0);
        }
      }
    });
  }
  test('other end tags do not end it', () => {
    everyPrefix(['<pre>\nx\n', '</div>\n', '</script', '\n', '</scripts>\n', 'after']);
  });
});

// With an option, a stream and a complete pass can be wrong in the same way. Compare both with a
// Marked that has no option.
describe('fenced code in a list item keeps its tabs with every option', () => {
  const all: Required<MarkdownOptions> = {
    tags: { stock: {} },
    cjkEmphasis: true,
    singleTilde: false,
    cjkUrlBoundary: true,
    math: { singleDollar: true },
    footnotes: true,
  };
  const settings: Record<string, MarkdownOptions> = { 'all of them': all };
  for (const [name, value] of Object.entries(all)) settings[name] = { [name]: value };
  for (const [name, options] of Object.entries(settings)) {
    test(name, () => {
      for (const text of [
        '- ```\n  \tx\n  ```',
        '1. Build\n\n   ~~~make\n   all:\n   \tcc a.c\n   \t\tb\n   ~~~\n2. Run',
      ]) {
        assert.match(marked.parse(text, { async: false }), /<code.*>[^<]*\t/);
        const whole = new Marked(createMarkdownExtension(options));
        const stream = createIncrementalLexer(options);
        const html = new Marked(createIncrementalLexer(options).extension);
        for (let end = 1; end <= text.length; end++) {
          const source = text.slice(0, end);
          const tokens = marked.lexer(source);
          assert.deepStrictEqual(whole.lexer(source), tokens, source);
          assert.deepStrictEqual(stream.write(source.slice(-1)), tokens, source);
          assert.equal(whole.parse(source), marked.parse(source), source);
          assert.equal(html.parse(source), marked.parse(source), source);
        }
      }
    });
  }
});
