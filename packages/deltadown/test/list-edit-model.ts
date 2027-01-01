import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Edit {
  fixed: string;
  tail: string;
  edit: string;
  kept: boolean;
  body: number[] | null;
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ListEditVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

let retained = 0;
let rejected = 0;
let prefixes = 0;
let labels = 0;
let strong = 0;
for (const options of [
  undefined,
  {
    cjkEmphasis: true,
    singleTilde: false,
    cjkUrlBoundary: true,
    tags: { stock: {}, reference: {} },
  },
]) {
  const reader = options ? new Marked(createMarkdownExtension(options)) : new Marked();
  for (const row of vectors) {
    const { fixed, tail, edit, kept, body } = JSON.parse(row) as Edit;
    const stream = createIncrementalLexer(options);
    const renderer = new Marked(createIncrementalLexer(options).extension);
    const history: [TokensList, TokensList][] = [];
    function check(source: string) {
      const actual = stream.update(source);
      const expected = reader.lexer(source);
      assert.deepStrictEqual(actual, expected, source);
      assert.equal(renderer.parse(source), reader.parse(source), source);
      history.push([actual, expected]);
      prefixes++;
      return actual;
    }
    const prior = check(fixed + tail);
    const before = stream.stats;
    const tokens = check(fixed + edit);
    assert.equal(stream.stats.writes, kept ? 2 : 1, row);
    if (kept) {
      const kind = tail.startsWith('**') ? 'paragraph' : 'list';
      const block = tokenAt(tokens, -1, kind);
      assert.notStrictEqual(block, tokenAt(prior, -1, kind));
      assert.equal(block.raw, edit);
      if (kind === 'paragraph') strong++;
      for (const [index, token] of prior.slice(0, -1).entries()) {
        assert.strictEqual(tokens[index], token, row);
      }
      assert.equal(stream.stats.lexCalls - before.lexCalls, body ? 0 : 1, row);
      assert.equal(stream.stats.lexUnits - before.lexUnits, body ? 0 : edit.length, row);
      if (body) {
        const item = tokenAt(tokens, -1, 'list').items[0];
        assert.ok(item);
        assert.equal(item.text, '**' + String.fromCharCode(...body) + '**');
        assert.equal(stream.stats.inlineCalls, before.inlineCalls);
        labels++;
      }
      retained++;
    } else {
      assert.notStrictEqual(tokens[0], prior[0], row);
      rejected++;
    }
    check(`${fixed}${edit} and [link]`);
    check(`${fixed}${edit} and [link]\n\n[link]: /late`);
    stream.reset();
    for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
  }
}
assert.deepStrictEqual(
  [vectors.length, retained, rejected, labels, strong, prefixes],
  [124, 126, 122, 74, 18, 992],
);
console.log(
  `Lean / JS / Marked agree on ${String(prefixes)} list and strong edit prefixes with ${String(retained)} retained and ${String(rejected)} discarded cuts, including ${String(labels)} direct labels.`,
);
