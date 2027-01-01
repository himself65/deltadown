import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Lexer, Marked, type Token } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  source: string;
  line: boolean;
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
let direct = 0;
for (const row of examples) {
  const { source, line, masked, maskedTokens, tokens } = JSON.parse(row) as Example;
  // Check the atomicity premise independently of the configured inline reader.
  assert.deepStrictEqual(Lexer.lexInline(masked), maskedTokens, masked);
  const full = reader.lexer(source);
  assert.deepStrictEqual(tokenAt(full, 0, 'paragraph').tokens, tokens, source);
  assert.equal(tokens.map((token) => token.raw).join(''), source);
  const stream = createIncrementalLexer(settings);
  // Feed the whole job once so a fallback hidden by the same final tokens fails here.
  assert.deepStrictEqual(stream.write(source), full, source);
  assert.equal(stream.stats.inlineCalls, 0, source);
  assert.equal(stream.stats.lexCalls, line ? 0 : 1, source);
  assert.equal(stream.stats.spanJobs, line ? 0 : 1, source);
  if (line) {
    const paragraph = tokenAt(full, 0, 'paragraph');
    assert.equal(full.length, 1, source);
    assert.equal(paragraph.raw, source);
    assert.equal(paragraph.text, source);
    assert.equal(Object.keys(full.links).length, 0, source);
    direct++;
  }
  stream.reset();
  let input = '';
  for (const unit of source.split('')) {
    input += unit;
    assert.deepStrictEqual(stream.write(unit), reader.lexer(input), input);
    prefixes++;
  }
  assert.deepStrictEqual(stream.end(), full, source);
}
assert.deepStrictEqual([examples.length, direct, prefixes], [63, 42, 2604]);
console.log(
  `Lean / JS / Marked agree on ${String(examples.length)} flat tag jobs (${String(direct)} direct paragraphs) and ${String(prefixes)} prefixes.`,
);
