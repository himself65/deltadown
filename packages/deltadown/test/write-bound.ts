// node test/write-bound.ts
// All units below are UTF-16 code units per write. Only the block calls
// have a two-pass budget. Prototype input includes Marked's recursive
// inline jobs, whereas stats.inlineUnits counts direct submissions only.
import assert from 'node:assert/strict';
import { createIncrementalLexer, type IncrementalLexer } from 'deltadown';
import { Lexer, marked, type TokensList } from 'marked';

const peaks = { block: 0, blockAndProbe: 0, direct: 0, prototype: 0 };
let writes = 0;
let twoPasses = 0;

function observe(stream: IncrementalLexer, chunk: string, source: string) {
  const { lex, inlineTokens } = Lexer.prototype;
  const blocks: number[] = [];
  const inline: number[] = [];
  const before = stream.stats;
  // Use the same two entry points as the growth experiment, including
  // calls originating inside Marked. Exclude the differential oracle.
  Lexer.prototype.lex = function (src) {
    blocks.push(src.length);
    return lex.call(this, src);
  };
  Lexer.prototype.inlineTokens = function (src, tokens) {
    inline.push(src.length);
    return inlineTokens.call(this, src, tokens);
  };
  const size = source.replace(/\r\n?/g, '\n').length;
  let actual: TokensList;
  try {
    actual = stream.write(chunk);
  } finally {
    Object.assign(Lexer.prototype, { lex, inlineTokens });
  }
  const after = stream.stats;
  const block = blocks.reduce((sum, n) => sum + n, 0);
  const blockAndProbe = block + after.tableUnits - before.tableUnits;
  const direct = blockAndProbe + after.inlineUnits - before.inlineUnits;
  const prototype = inline.reduce((sum, n) => sum + n, block);
  const diagnostic = JSON.stringify({ source, chunk, size, blocks });
  assert.equal(blocks.length, after.lexCalls - before.lexCalls, diagnostic);
  assert.equal(block, after.lexUnits - before.lexUnits, diagnostic);
  assert.ok(blocks.length <= 2, diagnostic);
  assert.ok(
    blocks.every((n) => n <= size),
    diagnostic,
  );
  assert.ok(block <= 2 * size, diagnostic);
  assert.deepStrictEqual(actual, marked.lexer(source), diagnostic);
  writes++;
  if (blocks.length === 2) twoPasses++;
  if (size) {
    peaks.block = Math.max(peaks.block, block / size);
    peaks.blockAndProbe = Math.max(peaks.blockAndProbe, blockAndProbe / size);
    peaks.direct = Math.max(peaks.direct, direct / size);
    peaks.prototype = Math.max(peaks.prototype, prototype / size);
  }
  return { size, blocks, inline, block, blockAndProbe, direct, prototype };
}

function replay(first: string, ...rest: string[]) {
  const stream = createIncrementalLexer();
  let source = first;
  let last = observe(stream, first, source);
  for (const chunk of rest) {
    if (!chunk) continue;
    source += chunk;
    last = observe(stream, chunk, source);
  }
  return last;
}

// Previously the sibling probe, list replay and document replay together
// consumed 42 + 46 + 62 units for 62 units of source. A real definition
// rejects the sibling probe and the older anchor can reject rebinding.
const start = 'See <a>[q]</a>\n\n- a\n- b';
const interrupted = replay(start, `${'z'.repeat(30)}\n\n[q]: /u`);
assert.equal(interrupted.size, 62);
assert.deepStrictEqual(interrupted.blocks, [42, 62]);
replay(start, `${'z'.repeat(4096)}\n\n[q]: /u`);

// A gap makes the outer list loose. The task list inside it has only
// one pass left, so it must not probe the last sibling first.
assert.deepStrictEqual(replay('- - [x] A\n  - [ ] B', '\n\n  C').blocks, [18, 24]);
assert.deepStrictEqual(replay('- - [x] A\n  - [ ] B\n    - Child', '\n\n  C').blocks, [28, 36]);

// A five-unit header lets the table probe and interrupting block pass
// each see an input as long as the entire normalized document.
const table = replay('x\n:-\n', '# heading');
assert.equal(table.blockAndProbe, 2 * table.size);

// Marked expands tabs in a list continuation, but drops the indentation of
// prose. Rebinding one reference submits no more than the document.
const tabs = replay(`- [q]\n${'\t'.repeat(64)}end\n\n[`, 'q]: /demo');
assert.ok(tabs.direct <= tabs.size);
assert.ok(tabs.blockAndProbe <= tabs.size);
// An anchor later in the stable prefix can force a replay after that job.
replay(`- [q]\n${'\t'.repeat(512)}end\n\nSee <a>[q]</a>\n\n[`, 'q]: /demo');

// Nested emphasis recursively submits overlapping strings. These are
// visible through Lexer.prototype.inlineTokens, even on a single write.
const emphasis = replay(`***${'x'.repeat(80)}***`);
assert.deepStrictEqual(emphasis.inline, [86, 84, 80]);
assert.ok(emphasis.prototype > 2 * emphasis.size);
assert.equal(emphasis.direct, emphasis.size);

// Growth uses cumulative prototype input over 16-unit chunks, divided
// by the raw length. Keep that separate from the per-write peak above.
const stars = '*'.repeat(32);
const nested = `${stars}${'x'.repeat(128)}${stars}`;
const growing = createIncrementalLexer();
let read = 0;
for (let i = 0; i < nested.length; i += 16) {
  const step = observe(growing, nested.slice(i, i + 16), nested.slice(0, i + 16));
  read += step.prototype;
}
assert.ok(read > 2 * nested.length);
console.log(
  `Nested emphasis over 16-unit chunks consumed ${String(read)} prototype units for ${String(nested.length)} raw units.`,
);

// The child already spent the speculative pass, then the gap makes the whole
// list loose. If the final parent pass throws, retry the original source including the failed CR.
{
  const stream = createIncrementalLexer();
  const before = '- # Intro\n  A';
  const delta = '\n\n  B\r';
  const saved = stream.write(before);
  const { lex } = Lexer.prototype;
  const calls: boolean[] = [];
  const failure = new Error('injected failure on parent replay');
  Lexer.prototype.lex = function (src) {
    calls.push(this.state.top);
    if (calls.length === 2) throw failure;
    return lex.call(this, src);
  };
  try {
    assert.throws(
      () => stream.write(delta),
      (error) => error === failure,
    );
  } finally {
    Lexer.prototype.lex = lex;
  }
  assert.deepStrictEqual(calls, [false, true]);
  assert.strictEqual(stream.end(), saved);
  assert.deepStrictEqual(stream.write('\n'), marked.lexer(`${before}${delta}\n`));
  assert.deepStrictEqual(saved, marked.lexer(before));
}

// Search a fixed cross-product of speculative starts, interruptions and
// chunk boundaries. Split CRLF and surrogate pairs count as two writes.
const starts = [
  start,
  '> - one\n> - two',
  '> A\n>\n> |a|\n> |-|\n> |x|',
  '- Intro\n\n  A',
  '1. Code\n\n   ~~~\n   x',
  '- a\n- b',
  '- [ ] first\n- [x] second\n-',
  'Intro\n\n- [ ] first\n- [x] second\n-',
  '- [x] first\n  - nested\n- [ ] second',
  'x\n:-\n',
  'x\n:-\nrow',
  '| a | b |\n|-|-|\n| c | d |\n| e',
  'See [q]\n\n[q]: /one\n[',
  'See <a>[q]</a>\n\n[',
  'Open [q]\n\n```js\nbody\n',
  'A [q] and **bold**',
];
for (const first of starts) {
  for (const end of [
    ' ',
    ' [x] ',
    '\n- next',
    '\n\n- [x] loose',
    '\n\n# heading',
    '\n> *quote*',
    '\n  ---',
    '\n   ~~~',
    '\n> - next',
    '\n\tcode',
    '\n\n[q]: /u',
    'q]: /u "title"',
    '\n```\n\n# after',
    '\n| [q] | 💡 |\n# stop',
    '\n\u2028\n---',
  ]) {
    for (const nl of ['\n', '\r\n']) {
      const base = first.replaceAll('\n', nl);
      const delta = end.replaceAll('\n', nl);
      for (let split = 0; split < delta.length; split++) {
        replay(base, delta.slice(0, split), delta.slice(split));
      }
    }
  }
}

console.log(
  `Verified ${String(writes)} writes including ${String(twoPasses)} two-pass writes. Observed peak input ratios`,
  peaks,
);
