import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Lexer, Marked, type Token } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  source: string;
  masked: string;
  maskedTokens: Token[];
  tokens: Token[];
}

const examples = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'FlatTagsVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

const settings = {
  tags: { stock: {}, reference: { attributes: ['url'] } },
  cjkEmphasis: true,
  cjkUrlBoundary: true,
  singleTilde: false,
};
const reader = new Marked(createMarkdownExtension(settings));
let prefixes = 0;
for (const row of examples) {
  const { source, masked, maskedTokens, tokens } = JSON.parse(row) as Example;
  // Check the atomicity premise independently of the configured inline reader.
  assert.deepStrictEqual(Lexer.lexInline(masked), maskedTokens, masked);
  const full = reader.lexer(source);
  assert.deepStrictEqual(tokenAt(full, 0, 'paragraph').tokens, tokens, source);
  assert.equal(tokens.map((token) => token.raw).join(''), source);
  const stream = createIncrementalLexer(settings);
  // Feed the whole job once so a fallback hidden by the same final tokens fails here.
  assert.deepStrictEqual(stream.write(source), full, source);
  assert.equal(stream.stats.spanJobs, 1, source);
  stream.reset();
  let input = '';
  for (const unit of source.split('')) {
    input += unit;
    assert.deepStrictEqual(stream.write(unit), reader.lexer(input), input);
    prefixes++;
  }
  assert.deepStrictEqual(stream.end(), full, source);
}
assert.deepStrictEqual([examples.length, prefixes], [63, 2604]);
console.log(
  `Lean / JS / Marked agree on ${String(examples.length)} flat tag jobs and ${String(prefixes)} prefixes.`,
);
