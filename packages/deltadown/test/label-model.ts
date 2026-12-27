import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Label {
  raw: string;
  body: string;
  steps: { line: string; pending: string; rest: string }[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'LabelVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);
let prefixes = 0;
let accepted = 0;
let rejected = 0;
let retained = 0;

function replay(chunks: string[]) {
  const stream = createIncrementalLexer();
  const parser = new Marked(createIncrementalLexer().extension);
  let source = '';
  const history = chunks.map((chunk) => {
    source += chunk;
    const actual = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(parser.parse(source), marked.parse(source), source);
    prefixes++;
    return { actual, expected, stats: stream.stats };
  });
  assert.deepStrictEqual(stream.end(), marked.lexer(source));
  stream.reset();
  for (const { actual, expected } of history) assert.deepStrictEqual(actual, expected);
  return history;
}

function check({ raw, body, steps }: Label) {
  let prior = '';
  const history = replay(
    steps.map(({ line, rest }) => {
      const source = rest ? `${line}\n\n${rest}` : line;
      assert.ok(source.startsWith(prior));
      const delta = source.slice(prior.length);
      prior = source;
      return delta;
    }),
  );
  const first = history[0];
  assert.ok(first);
  const strong = tokenAt(tokenAt(first.actual, 0, 'paragraph').tokens, 0, 'strong');
  assert.deepStrictEqual(strong, {
    type: 'strong',
    raw,
    text: body,
    tokens: [{ type: 'text', raw: body, text: body, escaped: false }],
  });
  let previousUnits = 0;
  for (const [i, { actual, stats }] of history.entries()) {
    const step = steps[i];
    assert.ok(step);
    const paragraph = tokenAt(actual, 0, 'paragraph');
    assert.equal(paragraph.raw, step.line);
    assert.equal(paragraph.text, step.line);
    assert.strictEqual(paragraph.tokens[0], strong);
    if (i) retained++;
    assert.deepStrictEqual(paragraph.tokens.slice(1), Lexer.lexInline(step.pending));
    assert.equal(actual[1]?.raw ?? '', step.rest ? '\n\n' : '');
    assert.equal(actual[2]?.raw ?? '', step.rest);
    assert.equal(stats.lexCalls, 0, step.line);
    assert.ok(stats.inlineUnits - previousUnits <= step.pending.length);
    previousUnits = stats.inlineUnits;
  }
}

for (const line of vectors.trim().split('\n')) {
  const vector = JSON.parse(line) as Label | { rejected: string };
  if ('rejected' in vector) {
    const [first] = replay([vector.rejected]);
    assert.equal(first?.stats.lexCalls, 1, vector.rejected);
    rejected++;
  } else {
    check(vector);
    accepted++;
  }
}
assert.equal(accepted, 54);
assert.equal(rejected, 18);
assert.equal(retained, 216);
const modeled = prefixes;

function last(chunks: string[]): TokensList {
  const final = replay(chunks).at(-1);
  assert.ok(final);
  return final.actual;
}

// These transitions change the block grammar or inline context.
const setext = last(['**Plan:** now', '\r', '\n===']);
assert.equal(tokenAt(setext, 0, 'heading').depth, 1);
const table = last(['**Plan:** now', ' | right\n--- | ---\n1 | 2']);
assert.equal(tokenAt(table, 0, 'table').rows.length, 1);
const late = last(['**See:** [x]', '\n\n[x]', ': /late']);
const early = last(['[x]: /early\n\n', '**See:** [x]', ' today']);
assert.equal(tokenAt(tokenAt(late, 0, 'paragraph').tokens, 2, 'link').href, '/late');
assert.equal(tokenAt(tokenAt(early, 2, 'paragraph').tokens, 2, 'link').href, '/early');
const anchor = last(['**Plan:** A', ' <a href="/">', '\n\nwww.example.net']);
assert.equal(tokenAt(anchor, 2, 'paragraph').tokens[0]?.type, 'text');
const inherited = last(['<a href="/"> text\n\n', '**Go** www.example.net']);
assert.equal(tokenAt(inherited, 2, 'paragraph').tokens[1]?.type, 'text');

// Non-BMP labels and incomplete delimiters at every UTF-16 cut.
const letters = last('**𝒜 𝟙：** See [a](/x)'.split(''));
assert.equal(tokenAt(tokenAt(letters, 0, 'paragraph').tokens, 0, 'strong').text, '𝒜 𝟙：');
console.log(
  `Lean / bundled JS / Marked agree on ${String(modeled)} prefixes of ${String(accepted)} accepted and ${String(rejected)} rejected label streams, ` +
    `${String(retained)} retained strong tokens. JS / Marked agree on ${String(prefixes - modeled)} extra prefixes.`,
);
