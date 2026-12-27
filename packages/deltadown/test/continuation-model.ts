import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

type Step =
  | { kind: 'delegate'; chunk: string }
  | {
      kind: 'append' | 'close';
      chunk: string;
      raw: string;
      text: string;
      pending: string;
      rest: string;
    };
interface Example {
  first: string;
  fixed: string;
  steps: Step[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ContinuationVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);

let prefixes = 0;
const counts = { append: 0, close: 0, delegate: 0, reuse: 0 };

function replay() {
  const stream = createIncrementalLexer();
  const rendered = createIncrementalLexer();
  const parser = new Marked(rendered.extension);
  const history: [TokensList, TokensList, TokensList][] = [];
  let source = '';

  function write(chunk: string) {
    prefixes++;
    source += chunk;
    const current = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(current, expected, source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([current, rendered.end(), expected]);
    for (const [old, parsed, stock] of history) {
      assert.deepStrictEqual(old, stock, source);
      assert.deepStrictEqual(parsed, stock, source);
    }
    return current;
  }
  return { stream, write };
}

function check({ first, fixed, steps }: Example, newline: string) {
  const { stream, write } = replay();
  const initial = tokenAt(write(first), 0, 'paragraph');
  const spans = Lexer.lexInline(fixed);
  const saved = initial.tokens.slice(0, spans.length);
  assert.deepStrictEqual(saved, spans);
  let source = first;
  for (const step of steps) {
    source += step.chunk;
    const prior = stream.stats;
    const current = write(step.chunk.replaceAll('\n', newline));
    const stats = stream.stats;
    counts[step.kind]++;
    if (step.kind === 'delegate') {
      // Delimiters can change the first line. All normalized input must
      // still be available to the block lexer, including a pending LF.
      assert.equal(stats.lexUnits - prior.lexUnits, source.length, source);
      continue;
    }

    const paragraph = tokenAt(current, 0, 'paragraph');
    assert.equal(paragraph.raw, step.raw);
    assert.equal(paragraph.text, step.text);
    assert.equal(step.text, fixed + step.pending);
    assert.deepStrictEqual(paragraph.tokens.slice(saved.length), Lexer.lexInline(step.pending));
    for (const [i, token] of saved.entries())
      assert.strictEqual(paragraph.tokens[i], token, source);
    if (saved.length) counts.reuse++;
    assert.equal(stats.lexCalls, prior.lexCalls, source);
    assert.ok(stats.inlineUnits - prior.inlineUnits <= step.pending.length, source);
    if (step.kind === 'close') {
      assert.equal(tokenAt(current, 1, 'space').raw, '\n\n');
      assert.equal(tokenAt(current, 2, 'paragraph').raw, step.rest);
    } else {
      assert.equal(current.length, 1);
    }
  }
}

const rows = vectors.trim().split('\n');
for (const row of rows) {
  const example = JSON.parse(row) as Example;
  check(example, '\n');
  check(example, '\r\n');
}
const modeled = prefixes;
assert.equal(rows.length, 192);
assert.equal(modeled, 1482);
assert.deepStrictEqual(counts, { append: 738, close: 180, delegate: 180, reuse: 612 });

// Outside the model, an already-delegated line can change the entire
// interpretation again. Also check split CRLF and non-BMP letters.
for (const parts of [
  ['One\nBeta\n', '-', ':', '\nThree'],
  ['One', '\nBeta', '\n=', '=', 'x'],
  ['One', '\nBeta\n', '===\n\nNext'],
  ['A *word* here', '\nBeta\n', ':-\n\nNext'],
  ['A *word* here', '\nLeft|Right', '\n-', '|-', '\n1|2'],
  ['**Plan:** now', '\r', '\nBeta', '\r', '\n', '\r', '\nNext'],
  ['One', '\n𝒜bc', '\n', '𝒜bc'],
  ['One', '\n\ud835', '\udc9cbc', ' more'],
  ['One', '\nSee [x]', '\n\n[x]', ': /late'],
  ['One', '\n<a href="/">', '\n\nwww.example.org'],
  ['**Plan:** now', '\nOne', '\n', '\n\nNext'],
  ['One *word', '\nTwo*', '\nThird  ', '\n', 'Fourth'],
  ['One', '\nBeta', '\n\n', 'Next'],
]) {
  const { write } = replay();
  for (const part of parts) write(part);
}
console.log(
  `Lean / bundled JS / Marked agree on ${String(modeled)} prefixes of ${String(2 * rows.length)} streams, ` +
    `including ${String(counts.append)} continuations, ${String(counts.close)} gaps and ${String(counts.delegate)} delegations. ` +
    `JS / Marked agree on ${String(prefixes - modeled)} extra prefixes.`,
);
