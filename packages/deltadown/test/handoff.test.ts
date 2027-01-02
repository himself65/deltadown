// The small stream reads the first text until the fast paths are loaded. The fast stream can take
// over after any write, and nothing may show that it did.
import assert from 'node:assert/strict';
import { env } from 'node:process';
import { Lexer, Marked, marked } from 'marked';
import { afterEach, beforeEach, test, vi } from 'vitest';
import type { Engine } from '../src/engine.js';
import { createFastStream } from '../src/fast.js';
import { compileGrammar, type MarkdownOptions } from '../src/grammar.js';
import { createSmallStream } from '../src/small.js';
import { cjk, cjkOptions, page } from './samples.js';

/** `HANDOFF=20000 npx vitest run test/handoff.test.ts` runs more random documents. */
const documents = Number(env.HANDOFF ?? 2000);

const options: MarkdownOptions = {
  ...cjkOptions,
  tags: { stock: {}, note: { attributes: ['id'] } },
};

/** A stream that changes its engine after `count` calls. */
function createHandoff(settings: MarkdownOptions | undefined, count: number) {
  const grammar = settings && compileGrammar(settings);
  const small = createSmallStream(grammar);
  let engine: Engine = small;
  let calls = 0;
  const next = () => {
    if (calls++ === count) engine = createFastStream(grammar, small.state());
    return engine;
  };
  return {
    write: (text: string) => next().write(text),
    update: (text: string) => next().update(text),
  };
}

function reader(settings?: MarkdownOptions) {
  const parser = settings ? new Marked(compileGrammar(settings).extension) : marked;
  return (text: string) => parser.lexer(text);
}

const definitions = `See [one], [two][one] and [three].

- [one] in a list
- a second item

[one]: /1 "First"
[two]: /2

| a | [one] |
|---|---|
| [two] | x |

> quote [one]

[three]: /3

The *end* [three].
`;

for (const [name, text, settings] of [
  ['stock', page, undefined],
  ['definitions', definitions, undefined],
  ['CJK', cjk, cjkOptions],
  [
    'tags',
    'A <stock>N|V</stock> b.\n\n| a |\n|---|\n| <note id="1">x|y</note> |\n\n- <stock>A',
    options,
  ],
] as const)
  test(`the fast stream can take over at every position: ${name}`, { timeout: 60_000 }, () => {
    const read = reader(settings);
    const expected = Array.from(text, (_, i) => read(text.slice(0, i + 1)));
    for (let at = 0; at < text.length; at++) {
      const stream = createHandoff(settings, at);
      for (let i = 0; i < text.length; i++) {
        const tokens = stream.write(text.charAt(i));
        // The text before the handoff is the same for all positions after it.
        if (i >= at - 1 && (i < at + 40 || i === text.length - 1))
          assert.deepStrictEqual(tokens, expected[i], `${String(at)}, ${String(i)}`);
      }
    }
  });

test('blocks and items keep their identity in the small stream and across the handoff', () => {
  const small = createSmallStream();
  small.write('# Title\n\nText\n\n- a\n- b\n- c');
  const before = small.end();
  const grown = small.write('d');
  assert.equal(grown[0], before[0]);
  assert.equal(grown[2], before[2]);
  const items = (tokens: typeof grown) => {
    const list = tokens.at(-1);
    assert.ok(list?.type === 'list');
    return list.items as unknown[];
  };
  assert.equal(items(grown)[0], items(before)[0]);
  assert.equal(items(grown)[1], items(before)[1]);

  const fast = createFastStream(undefined, small.state());
  assert.equal(fast.end(), grown);
  assert.equal(fast.write(''), grown);
  const after = fast.write('e');
  assert.equal(after[0], grown[0]);
  assert.equal(items(after)[1], items(grown)[1]);
  // The open item was ready to grow, so Marked did not have to read anything.
  assert.equal(fast.stats().lexCalls, small.stats().lexCalls);
});

const pieces = [
  ...[
    'a',
    'word ',
    'Some text. ',
    '中文，',
    '**',
    '*',
    '_',
    '~~',
    '`',
    '``',
    '[',
    ']',
    '(',
    ')',
    '<',
    '>',
  ],
  ...[
    '[id]',
    '[id]: /x\n',
    '\n[id]: /y "t"\n',
    ']:',
    ':',
    '[a](b)',
    '![i](j)',
    '\\',
    '&amp;',
    '|',
    '\t',
    '  ',
  ],
  ...[
    '\n',
    '\n',
    '\n\n',
    '\n\n',
    '\r',
    '\r\n',
    '\n  ',
    '\n    ',
    '# ',
    '\n## H\n',
    '\n---\n',
    '===\n',
  ],
  ...[
    '- ',
    '\n- x',
    '\n* y',
    '\n1. z',
    '\n  - n',
    '- [ ] ',
    '> ',
    '\n> q',
    '\n>\n',
    '\n```js\n',
    '\n```\n',
    '~~~\n',
  ],
  ...[
    'a | b\n',
    '--|--\n',
    '|---|---|\n',
    '| 1 | 2 |\n',
    '<div>\n',
    '</div>\n',
    '<!--',
    '-->',
    '<a href="x">',
    '</a>',
  ],
  ...['<stock>', '</stock>', '<note id="1">', '</note>', 'https://x.y/z', 'www.x.y', '1~2', '。'],
];

test('random documents, writes and edits', { timeout: 600_000 }, () => {
  let seed = 20261227;
  const random = (bound: number) => {
    seed = (seed + 0x6d2b79f5) | 0;
    let x = Math.imul(seed ^ (seed >>> 15), seed | 1);
    x ^= x + Math.imul(x ^ (x >>> 7), x | 61);
    return Math.floor((((x ^ (x >>> 14)) >>> 0) / 4294967296) * bound);
  };
  const text = (size: number) =>
    Array.from({ length: size }, () => pieces[random(pieces.length)] ?? '').join('');
  for (let n = 0; n < documents; n++) {
    const settings = n % 2 ? options : undefined;
    const read = reader(settings);
    const stream = createHandoff(settings, random(12));
    const steps: string[] = [];
    let source = '';
    for (let i = 0; i < 16; i++) {
      let tokens: ReturnType<typeof read>;
      if (random(8)) {
        const chunk = text(1 + random(4));
        source += chunk;
        tokens = random(4) ? stream.write(chunk) : stream.update(source);
        steps.push(`+${chunk}`);
      } else {
        source = source.slice(0, random(source.length + 1)) + text(random(3));
        tokens = stream.update(source);
        steps.push(`=${source}`);
      }
      assert.deepStrictEqual(tokens, read(source), `${String(n)}: ${JSON.stringify(steps)}`);
    }
  }
});

test('the fast stream repeats a write in which the small one failed', () => {
  const small = createSmallStream();
  small.write('# A\n\nb');
  const before = small.end();
  const { lex } = Lexer.prototype;
  Lexer.prototype.lex = () => {
    throw new Error('once');
  };
  try {
    assert.throws(() => small.write(' *c'), /once/);
  } finally {
    Lexer.prototype.lex = lex;
  }
  const fast = createFastStream(undefined, small.state());
  assert.equal(fast.end(), before);
  assert.deepStrictEqual(fast.write('*'), marked.lexer('# A\n\nb *c*'));
});

/** Calls this with hardly any stack left, then with a little more each time, until it returns. */
function squeeze(call: () => void, ...padding: number[]): void {
  try {
    squeeze(call, ...padding);
  } catch {
    call();
  }
}

test('an update that runs out of stack leaves no old text for the next one', () => {
  for (const create of [createSmallStream, createFastStream])
    for (const settings of [undefined, options]) {
      const grammar = settings && compileGrammar(settings);
      const read = reader(settings);
      let failures = 0;
      for (const next of ['', 'New', '- a\n- b\n\n[c]: /d\n\n[c]'])
        for (let size = 0; size < 20; size++) {
          const stream = create(grammar);
          stream.write('Old *text*\n\n- a\n- b');
          failures--;
          const update = () => {
            failures++;
            stream.update(next);
          };
          squeeze(update, ...Array.from({ length: size }, () => 0));
          assert.deepStrictEqual(stream.end(), read(next), next);
          assert.deepStrictEqual(stream.write('\n\nd'), read(`${next}\n\nd`));
        }
      // Once its code is warm, a small update can have enough stack at the first call.
      assert.ok(failures > 60);
    }
});

/** Runs this with an error in one of the calls of `Object.create`. Each lexer of Marked has one. */
function fails(at: number, run: () => void): boolean {
  const { create } = Object;
  const error = new RangeError('stack');
  let left = at;
  Object.assign(Object, {
    create(from: object | null): unknown {
      left--;
      if (!left) throw error;
      return create(from);
    },
  });
  try {
    run();
    return false;
  } catch (thrown) {
    assert.equal(thrown, error);
    return true;
  } finally {
    Object.assign(Object, { create });
  }
}

test('after an error the stream has one text, also if the call had hardly begun', () => {
  const old = 'Old *text*\n\n- a';
  for (const create of [createSmallStream, createFastStream]) {
    for (const next of ['', 'New', 'Old *text*\n\n- b', `${old}\n- b`]) {
      let at = 1;
      for (let failed = true; failed; at++) {
        const stream = create();
        stream.write(old);
        failed = fails(at, () => stream.update(next));
        const shown = failed ? (next.startsWith(old) ? old : '') : next;
        assert.deepStrictEqual(stream.end(), marked.lexer(shown), next);
        assert.deepStrictEqual(stream.write('\n\nc'), marked.lexer(`${next}\n\nc`), next);
      }
      // At least one call has failed.
      assert.ok(at > 2);
    }
    const stream = create();
    stream.write(old);
    assert.ok(fails(1, stream.reset));
    assert.deepStrictEqual(stream.end(), marked.lexer(old));
    assert.deepStrictEqual(stream.write('\n- b'), marked.lexer(`${old}\n- b`));
  }
});

beforeEach(() => {
  vi.resetModules();
});
afterEach(() => {
  vi.doUnmock('../src/fast.js');
});

/** Other streams that wait for the same import go on before this one. */
const loaded = async () => {
  await import('../src/fast.js').catch(() => undefined);
  await new Promise((done) => setTimeout(done));
};

test('a stream loads the fast paths in the background and then uses them', async () => {
  const { createIncrementalLexer } = await import('../src/index.js');
  const stream = createIncrementalLexer();
  const html = createIncrementalLexer();
  const parser = new Marked(html.extension);
  let source = '# Title\n\nSome plain';
  stream.write(source);
  assert.equal(parser.parse(source), marked.parse(source));
  stream.write(' words');
  source += ' words';
  assert.equal(stream.stats.lexCalls, 2);
  assert.equal(stream.incremental, true);
  const before = stream.end();
  await loaded();
  assert.equal(stream.end(), before);
  for (const chunk of [' and', ' more', '\n\n```js\nlet a', ' = 1;\n', '```\n\nEnd']) {
    source += chunk;
    assert.deepStrictEqual(stream.write(chunk), marked.lexer(source));
    assert.equal(parser.parse(source), marked.parse(source));
  }
  assert.ok(stream.stats.literals >= 3);
  // A new stream starts with them.
  const next = createIncrementalLexer();
  next.write('Some plain');
  next.write(' words');
  assert.equal(next.stats.literals, 1);
  stream.reset();
  assert.equal(stream.stats.writes, 0);
});

test('without the fast paths a stream goes on, and the next one tries again', async () => {
  vi.doMock('../src/fast.js', () => {
    throw new Error('offline');
  });
  const { createIncrementalLexer } = await import('../src/index.js');
  const stream = createIncrementalLexer();
  stream.write('Some plain');
  await loaded();
  assert.deepStrictEqual(stream.write(' *words*'), marked.lexer('Some plain *words*'));
  assert.equal(stream.stats.lexCalls, 2);

  vi.doUnmock('../src/fast.js');
  createIncrementalLexer();
  await loaded();
  stream.update('Other plain');
  stream.write(' words');
  assert.equal(stream.stats.literals, 1);
});

test('the eager entry has the fast paths from the start', async () => {
  const { createIncrementalLexer } = await import('../src/eager.js');
  const stream = createIncrementalLexer();
  stream.write('Some plain');
  stream.write(' words');
  assert.equal(stream.stats.literals, 1);
});
