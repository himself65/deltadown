import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { registerHooks } from 'node:module';
import { Lexer, Marked, marked, type Token, type Tokens } from 'marked';
import type { OpenInline } from '../src/inline.ts';

// The cut is not visible in the bundle, so read it from the source.
registerHooks({
  resolve(name, context, next) {
    const local = name.startsWith('./') && context.parentURL?.includes('/src/');
    return next(local ? name.replace(/\.js$/, '.ts') : name, context);
  },
});
const { classifyInline, continueParagraph, extendInline } = await import('../src/inline.ts');
const { compileGrammar } = await import('../src/grammar.ts');
const { hasLinkCursor } = await import('../src/link-run.ts');

const pieces = [
  ...['a', 'b ', ' ', '*', '**', '_', '__', '`', '``', '~', '~~', '[k]', '[', ']', '(/u)', '('],
  ...['![i](/i)', '[l](/u "t")', '\\', '\\*', '<b>', '</b>', '<', '>', '&', '&amp;', '&#', '9;'],
  ...['http://x.y', 'www.', 'c@d', '.e', '.', ',', '!', '猫', '，', '𝒳', '\ufe01', '\u00a0', '|'],
  ...['a_', '*"* ', '**.b** ', '**s** ', '*e*, ', '`c` ', '~~d~~ ', '_u_ ', '\u2028', '"', ':'],
  ...['\n', '\nb ', '  \n', '\n *c* ', '***x*** ', '[![i](/i)](/l) ', '[l](/a(b)c) ', '[a_b] '],
  ...['<a href="/">', '<pre>', '[l](/u(', '[l](</v>) ', '**a *b* c** ', '[*m*](/n) ', '\\猫', 'é_'],
  ...[
    '[l](/u "t(") ',
    'c@d.e ',
    'http://x.y/_z ',
    '![i *j*](/i "t") ',
    '～',
    '（',
    '1. ',
    '\ud835',
  ],
];
let state = 20_261_230;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
const text = (most: number) =>
  Array.from({ length: 1 + random(most) }, () => pieces[random(pieces.length)] ?? '').join('');
const units = (value: unknown) =>
  typeof value === 'string'
    ? Array.from({ length: value.length }, (_, i) => value.charCodeAt(i))
    : [];

interface View {
  kind: string;
  raw: number[];
  text: number[];
  href: number[];
  title: number[];
  autolink: boolean;
  inside: boolean;
  children: View[];
}
/** `Parts.view`: what the rules read from a span. */
function view(token: Token): View {
  const { type, raw, text, href, title, autolink, inLink, inRawBlock, tokens } =
    token as Tokens.Generic;
  return {
    kind: type,
    raw: units(raw),
    text: units(text),
    href: units(href),
    title: units(title),
    autolink: autolink === true,
    inside: inLink !== false || inRawBlock !== false,
    children: (tokens ?? []).map(view),
  };
}

/** `join` and `joins`. */
function join(place: Place, old: Token[], spans: Token[]): Token[] | undefined {
  const [first, ...rest] = spans;
  const { index, head } = place;
  const kept = old.slice(0, index);
  const span = old[index];
  if (!head || !span) return [...kept, ...spans];
  if (first?.type !== 'text') return [...kept, { ...span, raw: head, text: head }, ...spans];
  const next = first as Tokens.Text;
  if (next.text !== next.raw && head.includes('&')) return undefined;
  const joined = { ...span, raw: head + next.raw, text: head + next.text } as Token;
  return [...kept, joined, ...rest];
}

interface Place {
  index: number;
  head: string;
  cut: number;
}
const zero: Place = { index: 0, head: '', cut: 0 };
const placeOf = (open: OpenInline): Place => ({
  index: open.index,
  head: open.head?.raw ?? '',
  cut: open.token.text.length - open.pending.length,
});

/** The paragraph, the cut before the write, and the one that the lexer has after it. */
interface Search {
  source: string;
  paragraph: Tokens.Paragraph;
  start: Place;
  found: Place | undefined;
  rules?: [boolean, boolean, boolean];
}
const searches: Search[] = [];

/** The whole input is this paragraph. */
function paragraphOf(source: string): Tokens.Paragraph | undefined {
  const [first, other] = marked.lexer(source);
  return first?.type === 'paragraph' && !other && first.raw === source
    ? (first as Tokens.Paragraph)
    : undefined;
}
while (searches.length < 200_000) {
  const source = `${random(4) ? 'a' : ''}${text(8)}`;
  const paragraph = paragraphOf(source);
  if (!paragraph) continue;
  const open = classifyInline(paragraph);
  // A paragraph of plain lines is not searched, and a run of links has its own cursor.
  let found = open?.proseTail === undefined && open ? placeOf(open) : undefined;
  if (!open && !source.includes('\n') && !hasLinkCursor(paragraph)) found = zero;
  searches.push({ source, paragraph, start: zero, found });
}
const single = searches.length;
for (let i = 0; i < 60_000; i++) {
  let source = `a${text(3)}`;
  const first = paragraphOf(source);
  let open = first && classifyInline(first);
  for (let write = 0; open && write < 8; write++) {
    const start = placeOf(open);
    const chunk = text(2);
    source += chunk;
    const next =
      (open.lines ? undefined : extendInline(open, chunk, Lexer.lexInline)) ??
      continueParagraph(open, chunk, Lexer.lexInline);
    if (next?.kind !== 'inline') break;
    const paragraph = paragraphOf(source);
    assert.ok(paragraph);
    // The lexer joined these tokens at the cut, so this is the law on a chain of cuts.
    assert.deepStrictEqual(next.token, paragraph, JSON.stringify(source));
    const found = placeOf(next);
    // As long as the text after the cut is literal, the lexer does not search it.
    if (next.proseTail === undefined || found.cut !== start.cut)
      searches.push({ source, paragraph, start, found });
    open = next;
  }
}
// Follow a chain of configured cuts. Each new write must resume to exactly
// the tokens produced by a full parse with the same options.
const stock = searches.length;
const cases = [
  ...Array.from('。．，、？！：；（）【】「」『』〈〉《》“”‘’［］～…—', (mark) => [
    `~5，see https://x.y${mark}`,
    '猫',
    ' **b**',
  ]),
  ['~', '~later', '~~ end'],
  ['~5 cat', '~', ' end'],
  ['\\~5 cat', '~', ' end'],
  ['猫_x ~5 cat', '_', ' end'],
  ['https://x.y', '。', 'www.x.y'],
  ['HTTP://x.y。', 'x', '@y.z'],
  ['https://x.y).。', 'x', ' end'],
  ['https://x.y/_z。', 'x', ' end'],
  ['www.x.y。', 'x', '@y.z'],
  ['x@y.z。', 'x', '@y.z'],
];
for (const cjk of [false, true]) {
  for (const doubleTilde of [false, true]) {
    for (const cjkUrlBoundary of [false, true]) {
      const grammar = compileGrammar({
        cjkEmphasis: cjk,
        singleTilde: !doubleTilde,
        cjkUrlBoundary,
      });
      const reader = new Marked(grammar.extension);
      const inline = (raw: string) => Lexer.lexInline(raw, reader.defaults);
      for (const pieces of cases) {
        let source = 'p **x** ';
        let open: OpenInline | undefined;
        for (const piece of pieces) {
          const start = open ? placeOf(open) : zero;
          source += piece;
          const paragraph = reader.lexer(source)[0] as Tokens.Paragraph;
          assert.equal(paragraph.type, 'paragraph');
          open = open ? extendInline(open, piece, inline) : classifyInline(paragraph, grammar);
          assert.ok(open, source);
          assert.deepStrictEqual(open.token, paragraph, source);
          const rules: [boolean, boolean, boolean] = [cjk, doubleTilde, cjkUrlBoundary];
          searches.push({ source, paragraph, start, found: placeOf(open), rules });
        }
      }
    }
  }
}
const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'SettleVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    input: searches
      .map(({ source, paragraph, start, rules }) =>
        JSON.stringify({
          rules,
          index: start.index,
          head: units(start.head),
          cut: start.cut,
          raw: units(source),
          spans: paragraph.tokens.map(view),
        }),
      )
      .join('\n'),
    maxBuffer: 64 * 1024 * 1024,
  },
)
  .trim()
  .split('\n');
assert.equal(rows.length, searches.length);

const counts = { first: 0, later: 0, past: 0, resumed: 0 };
for (const [i, { source, paragraph, start, found }] of searches.entries()) {
  const [prose, [index, size, cut]] = JSON.parse(rows[i] ?? '') as [
    boolean,
    [number, number, number],
  ];
  const message = JSON.stringify([source, start]);
  // Wherever the lexer has a cut, the premise of the law holds. A stream reads a paragraph
  // that can still become a definition again, before it looks at this cut.
  assert.ok(prose || !found?.cut || (/^ *\[/.test(source) && source.includes(']:')), message);
  if (!prose) continue;
  const place = { index, head: paragraph.text.slice(cut - size, cut), cut };
  if (found) {
    assert.deepStrictEqual(found, place, message);
    if (i >= stock) continue;
    counts[i < single ? 'first' : 'later']++;
    const again = i < single ? undefined : classifyInline(paragraph);
    if (again && placeOf(again).cut < cut) counts.past++;
  }
  if (!cut) continue;
  for (const more of [source + text(2), source + text(5)]) {
    // Another block ends the paragraph, and `prose` rules out some characters in lines.
    const next = paragraphOf(more);
    if (!next?.text.startsWith(paragraph.text)) continue;
    if (more.includes('\n') && /[<\u2028]/.test(more)) continue;
    const tokens = join(place, paragraph.tokens, Lexer.lexInline(next.text.slice(cut)));
    if (!tokens) continue;
    assert.deepStrictEqual(tokens, next.tokens, JSON.stringify([source, more]));
    counts.resumed++;
  }
}
assert.deepStrictEqual(counts, { first: 174_267, later: 119_601, past: 1_928, resumed: 344_219 });
assert.equal(searches.length - stock, cases.length * 8 * 3);
console.log(
  'Lean and the lexer find the same 293868 cuts in paragraphs, and Marked keeps the spans before them in 344219 longer ones.',
);
