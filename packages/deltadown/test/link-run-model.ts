import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, Marked, marked, type Token } from 'marked';
import { tokenAt } from './tokens.ts';

interface LinkStep {
  source: string;
  raw: string;
  text: string;
  space: string;
  rest: string;
  prefix: Token[];
  tail: string;
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'LinkRunVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8', maxBuffer: 2 * 1024 * 1024 },
);
let prefixes = 0;
let delegated = 0;

function replay(steps: LinkStep[]) {
  const stream = createIncrementalLexer();
  const html = new Marked(createIncrementalLexer().extension);
  let source = '';
  let fixed: Token[] = [];
  const history = steps.map((step) => {
    assert.ok(step.source.startsWith(source));
    const prior = stream.stats;
    const actual = stream.write(step.source.slice(source.length));
    source = step.source;
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(html.parse(source), marked.parse(source), source);
    const block = tokenAt(actual, 0, 'paragraph');
    assert.equal(block.raw, step.raw);
    assert.equal(block.text, step.text);
    assert.equal(actual[1]?.raw ?? '', step.space);
    assert.equal(actual[2]?.raw ?? '', step.rest);
    for (const [index, span] of fixed.entries()) {
      assert.strictEqual(block.tokens[index], span, source);
    }
    fixed = block.tokens.slice(0, step.prefix.length);
    assert.deepStrictEqual(fixed, step.prefix);
    // A leading separator can coalesce with a partial label. Pass them
    // together to the reference, excluding all the completed links.
    const tail = step.tail ? Lexer.lexInline(step.tail) : [];
    assert.deepStrictEqual(block.tokens.slice(fixed.length), tail, source);
    assert.equal(stream.stats.lexCalls - prior.lexCalls, 0, source);
    assert.equal(stream.stats.inlineUnits - prior.inlineUnits, step.tail.length, source);
    assert.equal(stream.stats.inlineCalls - prior.inlineCalls, Number(!!step.tail), source);
    if (step.tail) delegated++;
    prefixes++;
    return { actual, expected };
  });
  stream.reset();
  for (const { actual, expected } of history) assert.deepStrictEqual(actual, expected);
}

const rows = vectors.trim().split('\n');
for (const row of rows) replay(JSON.parse(row) as Parameters<typeof replay>[0]);
assert.equal(rows.length, 27);
assert.equal(prefixes, 828);
assert.equal(delegated, 711);
console.log(
  `Lean / bundled JS / Marked agree on ${String(prefixes)} prefixes of ${String(rows.length)} link runs including ${String(delegated)} partial tails.`,
);
