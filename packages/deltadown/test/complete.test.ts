// The stream for versions of Marked without fast paths. An error can stop a call at any step, for
// example when the stack runs out. The first two tests stop it after it has taken a new text and
// before it has the tokens.
import assert from 'node:assert/strict';
import { Lexer, type MarkedOptions, marked } from 'marked';
import { afterEach, beforeEach, test, vi } from 'vitest';
import { noStats } from '../src/engine.js';
import type { IncrementalLexer } from '../src/types.js';

let broken = false;
/** The step that throws while `broken` is set. */
function step(): void {
  if (broken) throw new RangeError('stopped');
}

beforeEach(() => {
  vi.resetModules();
});
afterEach(() => {
  vi.doUnmock('marked');
  vi.doUnmock('../src/engine.js');
});

/** If this call throws, the stream has its text all the same, whatever comes next. */
async function checkError(call: (stream: IncrementalLexer) => unknown, text: string) {
  const { createCompleteStream } = await import('../src/complete.js');
  const stopped = () => {
    const stream = createCompleteStream();
    stream.write('Old');
    broken = true;
    try {
      assert.throws(() => call(stream), /stopped/);
    } finally {
      broken = false;
    }
    return stream;
  };
  for (const next of ['', text, `${text}er`, 'Old', 'Other'])
    assert.deepStrictEqual(stopped().update(next), marked.lexer(next));
  for (const chunk of ['', 'er'])
    assert.deepStrictEqual(stopped().write(chunk), marked.lexer(text + chunk));
}

test('an old text does not come back after an error while the stream forgets it', async () => {
  vi.doMock('marked', async (importOriginal) => ({
    ...(await importOriginal<typeof import('marked')>()),
    Lexer: class extends Lexer {
      constructor(options?: MarkedOptions) {
        step();
        super(options);
      }
    },
  }));
  await checkError((stream) => stream.update('New'), 'New');
  await checkError((stream) => stream.update(''), '');
  await checkError((stream) => {
    stream.reset();
  }, '');
});

test('a new text is not lost after an error before the stream reads it', async () => {
  vi.doMock('../src/engine.js', () => ({
    noStats: () => {
      let writes = 0;
      return {
        ...noStats(),
        get writes() {
          step();
          return writes;
        },
        set writes(count) {
          writes = count;
        },
      };
    },
  }));
  await checkError((stream) => stream.update('New'), 'New');
  await checkError((stream) => stream.write('er'), 'Older');
});

test('without an error the same text gives the same result and is not read again', async () => {
  const { createCompleteStream } = await import('../src/complete.js');
  const stream = createCompleteStream();
  const checkStats = (writes: number, lexUnits: number) => {
    const read = { writes, full: writes, lexCalls: writes, lexUnits };
    assert.deepStrictEqual(stream.stats, { ...noStats(), ...read });
  };
  const tokens = stream.write('Old');
  for (const same of [stream.write(''), stream.update('Old'), stream.end()])
    assert.strictEqual(same, tokens);
  checkStats(1, 3);
  stream.update('Older');
  checkStats(2, 8);
  // Another text starts the counters again.
  stream.update('New');
  checkStats(1, 3);
  stream.update('');
  checkStats(0, 0);
});
