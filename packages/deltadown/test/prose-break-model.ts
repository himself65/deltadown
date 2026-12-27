import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  first: string;
  fixed: string;
  steps: {
    chunk: string;
    raw: string;
    text: string;
    kept: number;
    spans: { type: 'text' | 'br'; raw: string }[];
  }[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ProseBreakVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);
let prefixes = 0;
let retained = 0;

function replay() {
  const stream = createIncrementalLexer();
  const rendered = createIncrementalLexer();
  const parser = new Marked(rendered.extension);
  const history: [TokensList, TokensList, TokensList][] = [];
  let source = '';
  function write(chunk: string) {
    prefixes++;
    source += chunk;
    const actual = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([actual, rendered.end(), expected]);
    for (const [prior, parsed, stock] of history) {
      assert.deepStrictEqual(prior, stock, source);
      assert.deepStrictEqual(parsed, stock, source);
    }
    return actual;
  }
  return { write, stream };
}

function check({ first, fixed, steps }: Example, newline: string) {
  const { stream, write } = replay();
  let previous = tokenAt(write(first), 0, 'paragraph');
  const offset = Lexer.lexInline(fixed).length;
  const before = stream.stats;
  for (const step of steps) {
    const current = tokenAt(write(step.chunk.replaceAll('\n', newline)), 0, 'paragraph');
    assert.equal(current.raw, step.raw);
    assert.equal(current.text, step.text);
    assert.deepStrictEqual(
      current.tokens.slice(offset),
      step.spans.map((span) =>
        span.type === 'br' ? span : { ...span, text: span.raw, escaped: false },
      ),
    );
    assert.equal(offset + step.kept, previous.tokens.length - 1);
    for (let i = 0; i < offset + step.kept; i++) {
      assert.strictEqual(current.tokens[i], previous.tokens[i], step.raw);
      if (current.tokens[i]?.type === 'br') retained++;
    }
    assert.equal(stream.stats.lexCalls, before.lexCalls, step.raw);
    assert.equal(stream.stats.inlineCalls, before.inlineCalls, step.raw);
    previous = current;
  }
}

const rows = vectors.trim().split('\n');
for (const row of rows) {
  const example = JSON.parse(row) as Example;
  check(example, '\n');
  check(example, '\r\n');
}
const modeled = prefixes;
assert.equal(rows.length, 36);
assert.equal(modeled, 816);
assert.equal(retained, 960);

// The complete pending input is still needed if syntax arrives later.
for (const chunks of [
  ['One', '  \r', '\nBeta', '  ', '\r', '\nGamma', '\n---'],
  ['A **plan**  ', '\nBeta  \nGamma', '\n:-', '\nRow'],
  ['One', '  \nBeta  \nGamma', ' *extra', '\nline*'],
  ['One', '  \nBeta  \nGamma', ' www', '.example.org'],
  ['A **plan** currently', '  \nBeta', '  \nGamma', ' [id]', '\n\n[id]: /late'],
  ['One', '  \nBeta', '\t  \nGamma', '\\', '\nDelta'],
]) {
  const { write } = replay();
  for (const chunk of chunks) write(chunk);
}
console.log(
  `Lean / bundled JS / Marked agree on ${String(modeled)} prefixes of ${String(rows.length * 2)} streams ` +
    `with ${String(retained)} retained hard breaks. JS / Marked agree on ${String(prefixes - modeled)} extra prefixes.`,
);
