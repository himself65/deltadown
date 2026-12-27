import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Lexer, Marked, type Token, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  source: string;
  masked: string;
  maskedTokens: Token[];
  tokens: Token[];
}

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TagMaskVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

const settings = { tags: { stock: {}, reference: { attributes: ['url'] } } };
const reader = new Marked(createMarkdownExtension(settings));
let prefixes = 0;
for (const line of rows) {
  const { source, masked, maskedTokens, tokens } = JSON.parse(line) as Example;
  // Check the model's atomicity premise on the actual stock inline parser.
  assert.deepStrictEqual(Lexer.lexInline(masked), maskedTokens, masked);
  const expected = reader.lexer(source);
  assert.deepStrictEqual(tokenAt(expected, 0, 'paragraph').tokens, tokens, source);

  const stream = createIncrementalLexer(settings);
  const renderer = new Marked(createIncrementalLexer(settings).extension);
  const history: [TokensList, TokensList][] = [];
  let input = '';
  for (const unit of source.split('')) {
    input += unit;
    const actual = stream.write(unit);
    const full = reader.lexer(input);
    assert.deepStrictEqual(actual, full, input);
    assert.equal(renderer.parse(input), reader.parse(input), input);
    assert.equal(renderer.parseInline(input), reader.parseInline(input), input);
    history.push([actual, full]);
    prefixes++;
  }
  assert.deepStrictEqual(stream.end(), expected, source);
  stream.reset();
  for (const [actual, full] of history) assert.deepStrictEqual(actual, full, source);
}
assert.deepStrictEqual([rows.length, prefixes], [32, 1564]);
console.log(
  `Lean / JS / configured Marked agree on ${String(rows.length)} nested tag cases and ${String(prefixes)} prefixes.`,
);
