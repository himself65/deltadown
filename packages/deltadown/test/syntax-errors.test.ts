// With formulas or footnotes a text is in two places: in the stream itself and, rewritten, in the
// one inside of it. An error can stop a call when only one of them has the new text.
import assert from 'node:assert/strict';
import { getDefaults, marked } from 'marked';
import { test, vi } from 'vitest';
import type { IncrementalLexer, MarkdownOptions } from '../src/index.js';
import { createStream } from '../src/stream.js';
import { withSyntax } from '../src/with-syntax.js';
import { squeeze } from './squeeze.js';

const settings: Record<string, MarkdownOptions> = {
  footnotes: { footnotes: true },
  math: { math: true },
  both: { math: true, footnotes: true },
};
const entries = {
  // These streams get the fast paths later, but not within a test that waits for nothing.
  small: () => import('../src/index.js'),
  fast: () => import('../src/eager.js'),
};
const cases = Object.entries(entries).flatMap(([kind, load]) =>
  Object.entries(settings).map(([name, options]) => ({ kind, load, name, options })),
);

async function setup({ kind, load, options }: (typeof cases)[number]) {
  vi.resetModules();
  const { createIncrementalLexer } = await load();
  const create = (text: string) => {
    const stream = createIncrementalLexer(options);
    stream.write(text);
    return stream;
  };
  const stream = create('Some plain');
  stream.write(' words');
  assert.equal(stream.stats.literals, kind === 'fast' ? 1 : 0);
  return { create, read: (text: string) => create(text).end() };
}

test.each(cases)('$kind, $name: a text that is nested too deeply can be replaced', async (item) => {
  const { create, read } = await setup(item);
  const stream = create('Old answer');
  // Marked calls itself for each level. With the backtick that is still missing, all of it is code.
  const deep = `[^1]: \`${'*a _b '.repeat(1200)}x${' b_ a*'.repeat(1200)}`;
  assert.throws(() => stream.update(deep), /stack/i);
  assert.deepStrictEqual(stream.update(`${deep}\``), read(`${deep}\``));
});

type Call = (stream: IncrementalLexer) => unknown;

const old = 'Old $$a$$ [^1]\n\n- a\n- b\n\n[^1]: Old *note*';
const next = 'New \\(b\\) [^1]\n\n[^1]: New *note*';
const more = ' and $$c$$';

/** What can fail in a stream with the old text, and the text that it would have then. */
const calls: [call: Call, text: string][] = [
  [(stream) => stream.update(next), next],
  [(stream) => stream.write(more), old + more],
  [
    (stream) => {
      stream.reset();
    },
    '',
  ],
];

test.each(cases)('$kind, $name: an error at any depth leaves no old text', async (item) => {
  const { create, read } = await setup(item);
  // Code that is new has to be compiled first, and none of the calls below has the stack for that.
  for (let i = 0; i < 5; i++) for (const [call] of calls) call(create(old));

  /** Streams in which this call failed, each with a little more stack than the one before. */
  function fail(call: Call, size: number): IncrementalLexer[] {
    const streams = Array.from({ length: 80 }, () => create(old));
    let tries = 0;
    const attempt = () => {
      const stream = streams[tries++];
      if (stream) call(stream);
    };
    squeeze(attempt, ...Array.from({ length: size }, () => 0));
    return streams.slice(0, tries - 1);
  }

  for (const [call, text] of calls) {
    let halfway = 0;
    for (let size = 0; size < 4; size++) {
      for (const then of [text, text + more, old, '']) {
        for (const stream of fail(call, size)) {
          assert.deepStrictEqual(stream.update(then), read(then));
          assert.deepStrictEqual(stream.write(more), read(then + more));
        }
      }
      for (const stream of fail(call, size)) {
        const tokens = stream.write(more);
        const shown = tokens.map(({ raw }) => raw).join('');
        assert.deepStrictEqual(tokens, read(shown));
        // Without the stack to begin, a call has done nothing.
        if (shown !== old + more) {
          assert.equal(shown, text + more);
          halfway++;
        }
      }
    }
    assert.ok(halfway > 0);
  }
});

test('the stream inside starts again too', () => {
  const inside = createStream();
  let halfway = false;
  const stream = withSyntax(
    {
      ...inside,
      // This one stops when it has forgotten its text, but still has the old tokens.
      update(text) {
        if (text === 'New') {
          halfway = true;
          throw new Error('stopped');
        }
        return halfway ? inside.end() : inside.update(text);
      },
      reset() {
        halfway = false;
        inside.reset();
      },
    },
    { math: true, singleDollar: false, footnotes: true },
    getDefaults(),
    createStream,
  );
  stream.write('Old');
  assert.throws(() => stream.update('New'), /stopped/);
  assert.deepStrictEqual(stream.update(''), marked.lexer(''));
});
