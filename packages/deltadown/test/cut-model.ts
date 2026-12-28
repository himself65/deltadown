import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked, type Token } from 'marked';

// Marked reads random documents, and the Lean model of a cut judges its tokens.
const pieces = [
  ...['a', 'b\n', '\n', '\n\n', '# h\n', '---\n', '- x\n', '1. y\n', '> q\n', '```\n', '~~~\n'],
  ...['<div>', '</x', '<!--', '-->', '<pre>', '</pre>\n', '>', '|a|\n', '|-|\n', '[k]', ']', '['],
  ...[']:', ': /u\n', '"t', '  ', '    ', '=\n', '**', '`', '\\', '*', '<x ', '<a ', '1', '&'],
  ...['<?', '?>', '\t', '- ', '2)', '\u00a0\n', '[k]: /u\n', '<!X', '[a\\]', ']: /u\n'],
];
let state = 1;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
const text = (most: number) =>
  Array.from({ length: 1 + random(most) }, () => pieces[random(pieces.length)]).join('');

function kind(token: Token): string {
  if (token.type === 'code') return 'codeBlockStyle' in token ? 'other' : 'fence';
  return ['list', 'heading', 'hr'].includes(token.type) ? token.type : 'other';
}

interface Split {
  tokens: Token[];
  before: string;
  /** The first is what follows in the document, the others are what could follow. */
  tails: string[];
}

const splits: Split[] = [];
const documents: { source: string; last: number }[] = [];
// The premises of the law for the text in the document itself.
while (documents.length < 300_000) {
  const source = text(9);
  const tokens = marked.lexer(source);
  if (Object.keys(tokens.links).length) continue;
  let before = '';
  for (const [i, token] of tokens.slice(0, -1).entries()) {
    before += token.raw;
    // Marked changes some raws, such as a tab in a list. Then there is no cut.
    if (!source.startsWith(before)) break;
    const tail = source.slice(before.length);
    const others = [tail + text(4), tail.charAt(0) + text(5), tail.charAt(0) + text(2)];
    splits.push({ tokens: tokens.slice(0, i + 1), before, tails: [tail, ...others] });
  }
  documents.push({ source, last: splits.length });
}

const answers = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'CutVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
    input: splits
      .map(({ tokens, tails }) => JSON.stringify([tokens.map((t) => [kind(t), t.raw]), tails]))
      .join('\n'),
  },
)
  .trim()
  .split('\n');
assert.equal(answers.length, splits.length);

let cuts = 0;
let laws = 0;
let labels = 0;
const offsets = splits.map(({ tokens, before, tails }, i) => {
  const [closed, quiet, ...bits] = (answers[i] ?? '').split('').map((bit) => bit === '1');
  assert.equal(bits.length, 2 * tails.length);
  if (!quiet || !bits[0]) return 0;
  cuts++;
  // `split`: the tokens before the cut stay, and Marked reads the text after it alone.
  for (const [j, tail] of tails.entries()) {
    if (!bits[2 * j]) continue;
    const alone = marked.lexer(tail);
    const free = bits[2 * j + 1];
    if (!free && !(closed && !Object.keys(alone.links).length)) continue;
    const whole = marked.lexer(before + tail);
    assert.deepStrictEqual([...whole], [...tokens, ...alone], JSON.stringify([before, tail]));
    assert.equal(Object.keys(whole.links).length, 0);
    laws++;
    if (!free) labels++;
  }
  return before.length;
});

// The stream reads no more than the text after the last cut of the model.
let first = 0;
let reads = 0;
let equal = 0;
let later = 0;
for (const { source, last } of documents) {
  const cut = Math.max(0, ...offsets.slice(first, last));
  first = last;
  if (!cut || source.includes(']:')) continue;
  const stream = createIncrementalLexer();
  stream.write(source);
  const { lexUnits, lexCalls } = stream.stats;
  const more = ' x\n# Next';
  assert.deepStrictEqual(stream.write(more), marked.lexer(source + more), JSON.stringify(source));
  if (stream.stats.lexCalls !== lexCalls + 1) continue;
  const read = stream.stats.lexUnits - lexUnits;
  const tail = source.length - cut + more.length;
  assert.ok(read <= tail, JSON.stringify([source, cut, read]));
  reads++;
  if (read === tail) equal++;
  else later++;
}

assert.deepStrictEqual(
  [splits.length, cuts, laws, labels, reads, equal, later],
  [174045, 36151, 142677, 26990, 22339, 21507, 832],
);
console.log(
  'Lean and Marked agree on 142677 texts after 36151 cuts, and the bundled JS reads no more than the text after the cut in 22339 streams.',
);
