import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked, type Token } from 'marked';

// Marked reads random documents, and the Lean model looks for cuts in its tokens.
const pieces = [
  ...['a', 'b\n', '\n', '\n\n', '# h\n', '---\n', '- x\n', '1. y\n', '> q\n', '```\n', '~~~\n'],
  ...['<div>', '</x', '<!--', '-->', '<pre>', '</pre>\n', '>', '|a|\n', '|-|\n', '[k]', ']', '['],
  ...[']:', ': /u\n', '"t', '  ', '    ', '=\n', '**', '`', '\\', '*', '<x ', '<a ', '1', '&'],
  ...['<?', '?>', '\t', '- ', '2)', '\u00a0\n', '[k]: /u\n', '<!X', '[a\\]', ']: /u\n', '</a>'],
  ...['# ', '- z', '+ *v', '3. w', '\u2028', '|b|\n|-|\n', '<a>', '1) t\n', '-', ' '],
];
let state = 1;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
const text = (most: number) =>
  Array.from({ length: 1 + random(most) }, () => pieces[random(pieces.length)]).join('');

function kind(token: Token): string {
  if (token.type === 'code') return 'codeBlockStyle' in token ? 'code' : 'fence';
  return token.type === 'list' && 'ordered' in token && token.ordered ? 'ordered' : token.type;
}

/** The last tag in the token leaves an anchor open, or a quote could hide such a tag. */
function leaks(token: Token): boolean {
  if (!/<a/i.test(token.raw)) return false;
  let open = false;
  let quote = false;
  function visit(node: object): void {
    if ('type' in node) {
      if (node.type === 'link' || node.type === 'image') return;
      if (node.type === 'blockquote') quote = true;
      if (node.type === 'html' && 'inLink' in node) open = node.inLink === true;
    }
    // The children of blocks, lists and tables, in the order of the document.
    for (const child of Object.values(node))
      if (typeof child === 'object' && child !== null) visit(child as object);
  }
  visit(token);
  return open || quote;
}

interface Document {
  tokens: Token[];
  source: string;
  more: string[];
  swaps: string[];
}
type Cut = [
  start: number,
  stop: number,
  ends: boolean,
  closed: boolean,
  quiet: boolean,
  texts: [covered: boolean, quiet: boolean][],
];

const documents: Document[] = [];
while (documents.length < 150_000) {
  const source = text(9);
  const tokens = marked.lexer(source);
  if (tokens.length < 2 || Object.keys(tokens.links).length) continue;
  documents.push({ tokens, source, more: ['', text(4), text(2)], swaps: [text(5), text(2)] });
}
const answers = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'CutVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    maxBuffer: 128 * 1024 * 1024,
    input: documents
      .map(({ tokens, ...rest }) =>
        JSON.stringify({
          tokens: tokens.map((token) => ({
            type: kind(token),
            raw: token.raw,
            leaks: leaks(token),
          })),
          ...rest,
        }),
      )
      .join('\n'),
  },
)
  .trim()
  .split('\n');
assert.equal(answers.length, documents.length);

let cuts = 0;
let interruptions = 0;
let laws = 0;
let labels = 0;
let reads = 0;
let equal = 0;
let less = 0;
for (const [i, { tokens, source, more, swaps }] of documents.entries()) {
  let from = 0;
  let last = 0;
  let end = 0;
  for (const [start, stop, ends, closed, quiet, texts] of JSON.parse(answers[i] ?? '') as Cut[]) {
    const first = tokens.slice(start, stop);
    const before = first.map(({ raw }) => raw).join('');
    if (!quiet) break;
    end = stop;
    from = last;
    last = from + before.length;
    cuts++;
    if (!ends) interruptions++;
    // The tokens before the cut stay, and Marked reads the text after it alone.
    const after = source.slice(last);
    const followers = [...more.map((m) => after + m), ...swaps.map((m) => after.charAt(0) + m)];
    for (const [j, follower] of followers.entries()) {
      const [covered, free] = texts[j] ?? [];
      if (!covered) continue;
      const alone = marked.lexer(follower);
      if (!free && !(closed && !Object.keys(alone.links).length)) continue;
      const whole = marked.lexer(before + follower);
      assert.deepStrictEqual([...whole], [...first, ...alone], JSON.stringify([before, follower]));
      assert.equal(Object.keys(whole.links).length, 0);
      laws++;
      if (!free) labels++;
    }
  }
  // The stream reads the text after the last cut of the model.
  if (source.includes(']:')) continue;
  const stream = createIncrementalLexer();
  stream.write(source);
  const { lexUnits, lexCalls } = stream.stats;
  const next = ' x\n# Next';
  assert.deepStrictEqual(stream.write(next), marked.lexer(source + next), JSON.stringify(source));
  if (stream.stats.lexCalls !== lexCalls + 1) continue;
  const read = stream.stats.lexUnits - lexUnits;
  const tail = source.length - last + next.length;
  assert.ok(read <= tail, JSON.stringify([source, last, read]));
  reads++;
  if (read === tail) equal++;
  else {
    // Only a list or a table can go on after its last cut. No other cut is missing in the model.
    const block = /^(?:list|ordered|table)$/;
    assert.ok(
      tokens.slice(end).some((token) => block.test(kind(token))),
      JSON.stringify(source),
    );
    less++;
  }
}
assert.deepStrictEqual(
  [documents.length, cuts, interruptions, laws, labels, reads, equal, less],
  [150000, 87475, 43669, 346428, 58151, 99867, 98785, 1082],
);
console.log(
  'Lean and Marked agree on 346428 texts after 87475 cuts, and the bundled JS reads no more than the model in 99867 streams.',
);
