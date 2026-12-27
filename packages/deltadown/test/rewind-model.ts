import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Marked } from 'marked';

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'RewindVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');
const grammar = {
  cjkEmphasis: true,
  singleTilde: false,
  cjkUrlBoundary: true,
  tags: { stock: { attributes: [] }, reference: { attributes: ['url'] } },
};
let retained = 0;
let prefixes = 0;
for (const config of [undefined, grammar]) {
  const reference = config ? new Marked(createMarkdownExtension(config)) : new Marked();
  for (const line of rows) {
    const { old, input, kept } = JSON.parse(line) as { old: string; input: string; kept: boolean };
    const tokens = createIncrementalLexer(config);
    const html = new Marked(createIncrementalLexer(config).extension);
    const prior = tokens.update(old);
    const original = reference.lexer(old);
    assert.deepStrictEqual(prior, original);
    assert.equal(html.parse(old), reference.parse(old));
    for (const more of ['', '\n\n[link]: /a', '\n\nSee [link]']) {
      const source = input + more;
      const result = tokens.update(source);
      assert.deepStrictEqual(result, reference.lexer(source), line);
      assert.equal(html.parse(source), reference.parse(source), line);
      if (!more) {
        assert.equal(result[0] === prior[0], kept, line);
        assert.equal(tokens.stats.writes, kept ? 2 : 1, line);
        if (kept) retained++;
      }
      assert.deepStrictEqual(prior, original);
      prefixes++;
    }
  }
}
assert.equal(rows.length, 97);
assert.ok(retained > 0 && retained < rows.length * 2);
console.log(
  `Lean / JS agree on ${String(retained)} retained and ${String(rows.length * 2 - retained)} discarded cuts, ${String(prefixes)} subsequent token and HTML comparisons.`,
);
