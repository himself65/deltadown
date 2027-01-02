import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, type Links, marked, type Token, type Tokens } from 'marked';

// Marked reads random documents, and the Lean model looks for cuts in its tokens.
const pieces = [
  ...['a', 'b\n', '\n', '\n\n', '# h\n', '---\n', '- x\n', '1. y\n', '> q\n', '```\n', '~~~\n'],
  ...['<div>', '</x', '<!--', '-->', '<pre>', '</pre>\n', '>', '|a|\n', '|-|\n', '[k]', ']', '['],
  ...[']:', ': /u\n', '"t', '  ', '    ', '=\n', '**', '`', '\\', '*', '<x ', '<a ', '1', '&'],
  ...['<?', '?>', '\t', '- ', '2)', '\u00a0\n', '[k]: /u\n', '<!X', '[a\\]', ']: /u\n', '</a>'],
  ...['# ', '- z', '+ *v', '3. w', '\u2028', '|b|\n|-|\n', '<a>', '1) t\n', '-', ' '],
  ...[
    '[K]: /v "t"\n',
    '"',
    "'",
    '(',
    ')',
    '[a]',
    '[k][a]',
    '![k]',
    '- [k]: /q\n',
    '[k]: /u\n\n',
    '[z]:\n',
  ],
  ...[
    '- ```\n  [q]: r\n  ```\n',
    '```\n[q]: r\n```\n',
    '- [ ] [k]\n',
    '\\\n',
    '[a]: <z>\n',
    '[x]: y w',
  ],
];
const letters = ['a', 'z ', '- b', '1. c', '<x>', '- **d', '[k]', '> ', '9', '2) e', '* f'];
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
  const seen = { open: false, quote: false };
  function visit(node: object): void {
    if ('type' in node) {
      if (node.type === 'link' || node.type === 'image') return;
      if (node.type === 'blockquote') seen.quote = true;
      if (node.type === 'html' && 'inLink' in node) seen.open = node.inLink === true;
    }
    // The children of blocks, lists and tables, in the order of the document.
    for (const child of Object.values(node))
      if (typeof child === 'object' && child !== null) visit(child as object);
  }
  visit(token);
  return seen.open || seen.quote;
}

/** Like the model: no open anchor, and no token with both an anchor and a bracket that has jobs. */
const linkable = (token: Token) =>
  !leaks(token) &&
  (/^(?:code|html|def|space)$/.test(token.type) ||
    !(token.raw.includes('[') && /<a/i.test(token.raw)));

/** The markers in fences inside a list, like in src/boundaries.ts. */
function fenced(token: Token): number {
  if (kind(token) === 'fence') {
    const lf = token.raw.indexOf('\n');
    const count = token.raw.split(']:').length - 1;
    return lf >= 0 && token.raw.indexOf(']:') > lf ? count : 0;
  }
  if (token.type !== 'list') return 0;
  const children = (token as Tokens.List).items.flatMap(({ tokens }) => tokens);
  return children.reduce((sum, child) => sum + fenced(child), 0);
}

/** `Reader.parse`: the tokens for this dictionary, whatever the text defines itself. */
function parse(links: Links, source: string): { tokens: Token[]; defs: Links } {
  const lexer = new Lexer();
  lexer.blockTokens(source, lexer.tokens);
  const defs = { ...lexer.tokens.links };
  for (const label of Object.keys(defs)) Reflect.deleteProperty(lexer.tokens.links, label);
  Object.assign(lexer.tokens.links, links);
  for (const { src, tokens } of lexer.inlineQueue) {
    lexer.state.inRawBlock = false;
    lexer.inlineTokens(src, tokens);
  }
  return { tokens: [...lexer.tokens], defs };
}
const link = (href: string) => ({ href, title: undefined });
const dictionaries: Links[] = [
  {},
  { k: link('/1') },
  { a: link('/2'), 'a\\]': link('/3'), z: link('/4') },
];

type Read = (text: string, old: Token[]) => Token[];
/**
 * `Jobs.build`: the same token with other results. Undefined where `Jobs.read` is none, that is
 * for tasks, anchors and tokens without jobs that hold a bracket. See `rebind`.
 */
function build(token: Token, read: Read): Token | undefined {
  const { type, raw } = token;
  if (!raw.includes('[') || type === 'code' || type === 'def' || type === 'html') return token;
  if (/<a/i.test(raw)) return;
  const walk = (children: Token[]) => {
    const next = children.map((child) => build(child, read));
    return next.includes(undefined) ? undefined : (next as Token[]);
  };
  if (type === 'paragraph' || type === 'heading' || type === 'text') {
    const block = token as Tokens.Paragraph;
    return { ...block, tokens: read(block.text, block.tokens) };
  }
  if (type === 'table') {
    const cell = (c: Tokens.TableCell) => ({ ...c, tokens: read(c.text, c.tokens) });
    const { header, rows, ...rest } = token as Tokens.Table;
    return { ...rest, header: header.map(cell), rows: rows.map((row) => row.map(cell)) };
  }
  if (type === 'list') {
    const items: Tokens.ListItem[] = [];
    for (const item of (token as Tokens.List).items) {
      const children = item.task ? undefined : walk(item.tokens);
      if (!children) return;
      items.push({ ...item, tokens: children });
    }
    return { ...token, items };
  }
  if (type !== 'blockquote') return;
  const children = walk((token as Tokens.Blockquote).tokens);
  return children && { ...token, tokens: children };
}

/** One job. The state of raw HTML starts again. */
function inline(links: Links, text: string): Token[] {
  const lexer = new Lexer();
  Object.assign(lexer.tokens.links, links);
  return lexer.inlineTokens(text);
}

interface Document {
  tokens: Token[];
  links: Links;
  source: string;
  more: string[];
  swaps: [keep: number, text: string][];
}
type Cut = [
  start: number,
  stop: number,
  rule: 'ends' | 'stops' | 'run',
  closed: boolean,
  safe: boolean,
  texts: [follows: boolean, fits: boolean][],
];

const documents: Document[] = [];
while (documents.length < 150_000) {
  const source = text(9);
  const own = documents.length % 3 ? parse({}, source).defs : dictionaries[random(3)];
  const links = own ?? {};
  const { tokens } = parse(links, source);
  if (tokens.length < 2) continue;
  documents.push({
    tokens,
    links,
    source,
    more: ['', text(4), text(2)],
    swaps: [
      [0, text(5)],
      [0, `${letters[random(letters.length)] ?? ''}${text(3)}`],
      [1 + random(4), text(4)],
      [random(source.length), text(2)],
    ],
  });
}
const answers = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'CutVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    maxBuffer: 128 * 1024 * 1024,
    input: documents
      .map(({ tokens, source, more, swaps }) =>
        JSON.stringify({
          tokens: tokens.map((token) => ({
            type: kind(token),
            raw: token.raw,
            leaks: leaks(token),
            defines: token.type === 'def',
            fenced: fenced(token),
          })),
          source,
          more,
          swaps,
        }),
      )
      .join('\n'),
  },
)
  .trim()
  .split('\n');
assert.equal(answers.length, documents.length);

const counts = {
  cuts: 0,
  ends: 0,
  stops: 0,
  run: 0,
  defined: 0,
  kept: 0,
  swapped: 0,
  joined: 0,
  linked: 0,
  turned: 0,
};
let reads = 0;
let equal = 0;
let less = 0;
for (const [i, { tokens, links, source, more, swaps }] of documents.entries()) {
  // Another dictionary changes only the results of the jobs.
  const other = dictionaries[i % dictionaries.length] ?? {};
  const same = tokens.map((token) =>
    build(token, (job, old) => {
      if (tokens.every(linkable))
        assert.deepStrictEqual(old, inline(links, job), JSON.stringify(source));
      return old;
    }),
  );
  if (tokens.every(linkable) && !same.includes(undefined)) {
    const next = tokens.map((token) => build(token, (job) => inline(other, job)));
    assert.deepStrictEqual(next, parse(other, source).tokens, JSON.stringify(source));
    if (source.includes('[')) counts.linked++;
  }
  // Only the targets of the labels matter, not how the dictionary came about.
  const labels = Object.entries(links).reverse();
  if (labels.length > 1) {
    const turned = parse(Object.fromEntries(labels), source).tokens;
    assert.deepStrictEqual(turned, tokens, JSON.stringify(source));
    counts.turned++;
  }
  let last = 0;
  let end = 0;
  for (const [start, stop, rule, closed, safe, texts] of JSON.parse(answers[i] ?? '') as Cut[]) {
    const first = tokens.slice(start, stop);
    const before = first.map(({ raw }) => raw).join('');
    const after = source.slice(last + before.length);
    counts.cuts++;
    counts[rule]++;
    const { defs } = parse({}, before);
    if (Object.keys(defs).length) counts.defined++;
    // The tokens before the cut stay, and Marked reads the text after it alone.
    const followers = [
      ...more.map((m) => after + m),
      ...swaps.map(([n, m]) => after.slice(0, n) + m),
    ];
    for (const [j, follower] of followers.entries()) {
      const [follows, fits] = texts[j] ?? [];
      if (!follows || !(closed || fits)) continue;
      const message = JSON.stringify([before, after, follower]);
      const alone = parse(links, follower);
      const whole = parse(links, before + follower);
      assert.deepStrictEqual(whole.tokens, [...first, ...alone.tokens], message);
      assert.deepStrictEqual(whole.defs, { ...alone.defs, ...defs }, message);
      counts.kept++;
      if (!follower.startsWith(after)) counts.swapped++;
      if (!safe) continue;
      const fresh = dictionaries[(i + j) % dictionaries.length] ?? {};
      const linked = parse(fresh, before).tokens;
      assert.ok(linked.every(linkable), message);
      assert.deepStrictEqual(
        parse(fresh, before + follower).tokens,
        [...linked, ...parse(fresh, follower).tokens],
        message,
      );
      counts.joined++;
    }
    if (!closed && !texts[0]?.[1]) continue;
    end = stop;
    last += before.length;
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
  [counts, reads, equal, less],
  [
    {
      cuts: 93123,
      ends: 47622,
      stops: 43118,
      run: 2383,
      defined: 9476,
      kept: 399867,
      swapped: 69833,
      joined: 390290,
      linked: 103124,
      turned: 17751,
    },
    39893,
    39569,
    324,
  ],
);
console.log(
  'Lean and Marked agree on 399867 texts after 93123 cuts and on the jobs of 103124 documents, and the bundled JS reads no more than the model in 39893 streams.',
);
