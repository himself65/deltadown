import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type Token, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  steps: { chunk: string; raw: string; text: string; delta: string }[];
  retain: '' | 'paragraph' | 'item';
  reject: string | null;
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'QuoteLinesVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);
let prefixes = 0;
let rejected = 0;
let retained = 0;

function replay() {
  const stream = createIncrementalLexer();
  const rendered = createIncrementalLexer();
  const parser = new Marked(rendered.extension);
  const history: [TokensList, TokensList, TokensList][] = [];
  let source = '';
  let writes = 0;

  function write(chunk: string) {
    prefixes++;
    source += chunk;
    if (chunk) writes++;
    const current = stream.write(chunk);
    assert.equal(stream.stats.writes, writes, source);
    const expected = marked.lexer(source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    history.push([current, rendered.end(), expected]);
    for (const [direct, parsed, stock] of history) {
      assert.deepStrictEqual(direct, stock, source);
      assert.deepStrictEqual(parsed, stock, source);
    }
    return current;
  }
  return { stream, write };
}

function check({ steps, retain, reject }: Example, newline: string) {
  const { stream, write } = replay();
  let child = '';
  let saved: Token | undefined;
  for (const [index, step] of steps.entries()) {
    const before = stream.stats;
    const current = write(step.chunk.replaceAll('\n', newline));
    assert.equal(current.length, 1);
    const quote = tokenAt(current, 0, 'blockquote');
    child += step.delta;
    assert.equal(child, step.text);
    assert.equal(quote.raw, step.raw);
    assert.equal(quote.text, step.text);
    assert.deepStrictEqual(quote.tokens, Array.from(marked.lexer(child)), step.raw);
    if (index > 0) assert.equal(stream.stats.full, before.full, step.raw);

    // The second write initializes the child. The first stable paragraph
    // or list item must then survive edits to its following sibling.
    if (retain && index > 0) {
      const first =
        retain === 'paragraph'
          ? tokenAt(quote.tokens, 0, 'paragraph')
          : tokenAt(quote.tokens, 0, 'list').items[0];
      assert.ok(first);
      if (saved) {
        assert.strictEqual(first, saved, step.raw);
        retained++;
      }
      saved = first;
    }
  }
  if (reject !== null) {
    // The model leaves this transition to the outer lexer.
    write(reject.replaceAll('\n', newline));
    rejected++;
  }
}

const rows = vectors.trim().split('\n');
for (const row of rows) {
  const example = JSON.parse(row) as Example;
  check(example, '\n');
  check(example, '\r\n');
}
const modeled = prefixes - rejected;
assert.equal(rows.length, 38);
assert.equal(modeled, 444);
assert.equal(rejected, 28);
assert.equal(retained, 16);

// Raw split CRLF and surrogates, plus further writes after the guard
// fails. The outer grammar can change a nested list or resolve a link.
for (const parts of [
  ['>', ' ', 'A\r', '\n', '>', ' ', '\r', '\n>', 'B', '\r', '\n'],
  ['> A', '\r', '>', '\r', '\n', '>', ' ', '\ud83d', '\ude00'],
  ['> - one', '\n> - two', '\n', 'lazy', '\n> - three'],
  ['> A', '\n> B', '\n>', '\tC', '\n> D'],
  ['> A', '\n> B', '\n> > inner', '\nlazy', '\n> back'],
  ['> A', '\n> B', '\n> [x]', '\n\n[x]', ': /late'],
  ['> A', '\n> B', '\n> <a>', '\n\nwww.example.org'],
  ['> A', '\n> B', '\n', '\n', '> separate'],
  ['> A', '\n> B', '\n', '---', '\n> next'],
]) {
  const { write } = replay();
  for (const part of parts) write(part);
}
console.log(
  `Lean / bundled JS / Marked agree on ${String(modeled)} explicit quote prefixes of ${String(rows.length * 2)} streams ` +
    `with ${String(retained)} retained children. JS / Marked agree on ${String(rejected)} guard exits and ` +
    `${String(prefixes - modeled - rejected)} extra prefixes.`,
);
