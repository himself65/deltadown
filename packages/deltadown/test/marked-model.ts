// Marked and the Lean model of its lexer read the same documents. The theorems about Marked in
// proofs/Incremental/Marked are theorems about this model.
//
// Usage: node test/marked-model.ts [seed] [documents per alphabet] [pieces per document]
// With SPECS=1 it also reads the examples of CommonMark and GFM, which it downloads.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createIncrementalLexer } from 'deltadown';
import type { Lexer, Token, Tokens } from 'marked';
import * as stock from 'marked';
import { alphabets } from './alphabets.ts';
import { corners } from './corners.ts';
import { loadExamples } from './examples.ts';
import { ask } from './lean.ts';
import { limits, page, sweep } from './samples.ts';
import { tables } from './unicode.ts';

const [seed = 1, count = 2000, most = 14] = process.argv.slice(2).map(Number);
let state = seed;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
const documents = [page, ...sweep, ...limits, ...corners];
for (const alphabet of Object.values(alphabets))
  for (let i = 0; i < count; i++)
    documents.push(
      Array.from({ length: 1 + random(most) }, () => alphabet[random(alphabet.length)]).join(''),
    );
const pieces = Object.values(alphabets).flat();
for (let i = 0; i < 3 * count; i++) {
  let source = corners[random(corners.length)] ?? '';
  for (let edits = 1 + random(5); edits; edits--) {
    const at = random(source.length + 1);
    const more =
      (random(4) ? pieces[random(pieces.length)] : corners[random(corners.length)]) ?? '';
    source = source.slice(0, at) + (random(4) ? more : '') + source.slice(at + random(2));
  }
  documents.push(source);
}
const specs = process.env.SPECS === '1' ? await loadExamples() : [];
for (const { examples } of specs) documents.push(...examples.map(({ markdown }) => markdown));

// If a lazy line follows a line of markers, Marked lexes the text of the item ahead. All items of a
// document share 20000 units for this, besides what each of them has for itself.
const allowance = 20000;
const nested = (least: number, more: number) => '- '.repeat(least + random(more));
for (let i = 0; i < count / 20; i++) {
  const items = Array.from({ length: 4 }, () => `- x\n  ${nested(20, 40)}1.\nlazy\n`);
  documents.push([`${nested(90, 60)}1.\nlazy\n`, ...items].join('\nText\n\n'));
}

/** Marked, but the items share as many units as this says. */
const units = { shared: allowance };
Object.assign(globalThis, { units });
const parts = readFileSync(new URL(import.meta.resolve('marked')), 'utf8').split('??2e4');
assert.equal(parts.length, 2);
const code = Buffer.from(parts.join('??globalThis.units.shared')).toString('base64');
const marked = (await import(`data:text/javascript;base64,${code}`)) as typeof stock;

/** How many units the items of this document have to share, or Marked reads something else. */
function needed(source: string): number {
  const tokens = (shared: number) => {
    units.shared = shared;
    return JSON.stringify(new marked.Lexer().lex(source));
  };
  let [less, enough] = [-1, 5 * allowance];
  const expected = tokens(enough);
  while (enough - less > 1) {
    const middle = Math.floor((less + enough) / 2);
    if (tokens(middle) === expected) enough = middle;
    else less = middle;
  }
  return enough;
}
const longItems = [
  () => `${nested(6, 24)}1.\nlazy\n`,
  () => `- x\n  ${nested(6, 24)}1.\nlazy\n`,
  () => `> ${nested(6, 24)}1.\n> lazy\n`,
  () => `${'> '.repeat(5 + random(20))}1.\nlazy\n`,
  () => `${'1. '.repeat(5 + random(12))}-\nlazy\n`,
  () => `- a${'\n  1.\nb'.repeat(3 + random(20))}\n`,
  () => `- a\n  ${nested(6, 24)}\n  b${'\n1.\nb'.repeat(3 + random(25))}\n  - \nlazy\n`,
  // While the lexer reads this item ahead, it reads another item ahead.
  () => `- a${'\n  1.\nb'.repeat(9 + random(12))}\n  - x\n\n    1.\n  b\n  1.\nlazy\n`,
];
const shortItems = [
  ...['- ', '- ', '1. ', '> ', '-', '1.', '2. ', '* ', '  ', '    ', '\t', '\n', '\n\n', '- x\n'],
  ...['1.\n', '> 1.\n', '- x\n  - 1.\n', '- 1.\nb\n', 'lazy', 'lazy\n', '|a|\n|-|\n', '```\n'],
];
/** Documents with exactly the number of units that they need, and with one less. */
const scarce: [shared: number, source: string][] = [];
while (scarce.length < count) {
  const source = Array.from({ length: 1 + random(most) }, () =>
    random(3) ? shortItems[random(shortItems.length)] : longItems[random(longItems.length)]?.(),
  ).join('');
  const shared = needed(source);
  if (shared) scarce.push([shared, source], [shared - 1, source]);
}
const samples = [
  ...documents.map((source): [shared: number, source: string] => [allowance, source]),
  ...scarce,
];

// Lean has no half of a surrogate pair in its strings, so both sides write another character.
const encode = (text: string) =>
  text.replace(/[\ud800-\udfff]/g, (unit) => String.fromCodePoint(0x100000 + unit.charCodeAt(0)));
const option = (text: string | null | undefined) =>
  text === undefined || text === null ? null : encode(text);

// The model has the classes of ASCII, and its letters and numbers are never a mark or white space.
// In the engine this is so for every character: proofs/Incremental/Marked/Tables.lean.
for (let c = 0; c < 128; c++) {
  const text = String.fromCharCode(c);
  const letter = /[A-Za-z]/.test(text);
  assert.equal(/\p{L}/u.test(text), letter);
  assert.equal(/\p{N}/u.test(text), /[0-9]/.test(text));
  assert.ok(!/[\p{M}\p{Cf}]/u.test(text));
  assert.equal(/[\p{P}\p{S}]/u.test(text), /[!-/:-@[-`{-~]/.test(text));
  assert.equal(text.toLowerCase(), letter ? String.fromCharCode(c | 32) : text);
  assert.equal(text.toUpperCase(), letter ? String.fromCharCode(c & ~32) : text);
}
for (let c = 0; c <= 0x10ffff; c++) {
  const text = String.fromCodePoint(c);
  if (/[\p{L}\p{N}]/u.test(text)) assert.ok(!/[\p{P}\p{S}\s]/u.test(text));
}

/** A token as the model writes it: its source, its fields and its children. */
type Row = [raw: string, fields: unknown[], children: Row[]];

/** `jobs` has the text that the inline lexer reads for these children. */
function row(token: Token, jobs: Map<unknown, string>): Row {
  const raw = encode(token.raw);
  const rows = (tokens: Token[] | undefined) => (tokens ?? []).map((t) => row(t, jobs));
  const job = (tokens: Token[] | undefined) => {
    const text = jobs.get(tokens);
    assert.ok(text !== undefined);
    return encode(text);
  };
  switch (token.type) {
    case 'space':
    case 'hr':
    case 'br':
      return [raw, [token.type], []];
    case 'code': {
      const { text, lang, codeBlockStyle } = token as Tokens.Code;
      assert.equal(codeBlockStyle, lang === undefined ? 'indented' : undefined);
      return [raw, ['code', encode(text), option(lang)], []];
    }
    case 'heading': {
      const { depth, text, tokens } = token as Tokens.Heading;
      assert.equal(job(tokens), encode(text));
      return [raw, ['heading', depth, encode(text)], rows(tokens)];
    }
    case 'blockquote': {
      const { text, tokens } = token as Tokens.Blockquote;
      return [raw, ['blockquote', encode(text)], rows(tokens)];
    }
    case 'list': {
      const { ordered, start, loose, items } = token as Tokens.List;
      assert.equal(ordered, start !== '');
      return [raw, ['list', ordered ? start : null, loose], rows(items)];
    }
    case 'list_item': {
      const { text, task, checked, loose, tokens } = token as Tokens.ListItem;
      return [raw, ['list_item', encode(text), task, checked ?? null, loose], rows(tokens)];
    }
    case 'checkbox':
      return [raw, ['checkbox', (token as Tokens.Checkbox).checked], []];
    case 'html': {
      if (token.block !== false) {
        const { text, pre } = token as Tokens.HTML;
        return [raw, ['html', encode(text), pre], []];
      }
      const { text, inLink, inRawBlock } = token as Tokens.Tag;
      return [raw, ['tag', encode(text), inLink, inRawBlock], []];
    }
    case 'def': {
      const { tag, href, title } = token as Tokens.Def;
      return [raw, ['def', encode(tag), encode(href), option(title)], []];
    }
    case 'table': {
      const { align, header, rows: body } = token as Tokens.Table;
      const cell = (c: Tokens.TableCell): Row => {
        assert.equal(job(c.tokens), encode(c.text));
        return ['', ['cell', encode(c.text), c.header, c.align], rows(c.tokens)];
      };
      const lines = [header, ...body].map((cells): Row => ['', ['row'], cells.map(cell)]);
      return [raw, ['table', align], lines];
    }
    case 'paragraph': {
      const { text, tokens } = token as Tokens.Paragraph;
      return [raw, ['paragraph', encode(text), job(tokens)], rows(tokens)];
    }
    case 'text': {
      // In a block this type has children. In a job it is plain text.
      const { text, tokens, escaped } = token as Tokens.Text;
      if (!('tokens' in token)) return [raw, ['words', encode(text), escaped ?? null], []];
      return [raw, ['text', encode(text), job(tokens)], rows(tokens)];
    }
    case 'escape':
    case 'codespan':
      return [raw, [token.type, encode((token as Tokens.Codespan).text)], []];
    case 'strong':
    case 'em':
    case 'del': {
      const { text, tokens } = token as Tokens.Strong;
      return [raw, [token.type, encode(text)], rows(tokens)];
    }
    case 'link':
    case 'image': {
      const { href, title, text, tokens } = token as Tokens.Link;
      const auto = 'autolink' in token && token.autolink === true;
      const fields = [token.type, auto, encode(href), option(title), encode(text)];
      return [raw, fields, rows(tokens)];
    }
    default:
      throw new Error(token.type);
  }
}

/** The definitions, sorted by label. Only the first one of a label counts. */
function sorted(links: [string, string, string | null][]) {
  const seen = new Map<string, [string, string, string | null]>();
  for (const link of links) if (!seen.has(link[0])) seen.set(link[0], link);
  return [...seen.values()].sort(([a], [b]) => (a < b ? -1 : Number(a > b)));
}

/** What Marked reads. `lex` does the same, but it does not show the jobs. */
function read(source: string, MarkedLexer: typeof Lexer) {
  const lexer = new MarkedLexer();
  lexer.blockTokens(source.replace(/\r\n|\r/g, '\n'), lexer.tokens);
  const jobs = new Map(lexer.inlineQueue.map(({ src, tokens }) => [tokens, src]));
  for (const { src, tokens } of lexer.inlineQueue) {
    lexer.state.inRawBlock = false;
    lexer.state.inLink = false;
    lexer.inlineTokens(src, tokens);
  }
  assert.deepStrictEqual(lexer.tokens, new MarkedLexer().lex(source));
  const links = Object.entries(lexer.tokens.links).map(
    ([label, { href, title }]): [string, string, string | null] => [
      encode(label),
      encode(href),
      option(title),
    ],
  );
  return [lexer.tokens.map((token) => row(token, jobs)), sorted(links)];
}

/** What the model reads. */
const lines = await ask('MarkedVectors', [
  tables(samples.map(([, source]) => source)),
  ...samples.map(([shared, source]) => [shared, encode(source.replace(/\r\n|\r/g, '\n'))]),
]);
assert.equal(lines.length, samples.length);
const kinds = new Map<string, number>();
function visit([, [kind], children]: Row) {
  kinds.set(String(kind), (kinds.get(String(kind)) ?? 0) + 1);
  children.forEach(visit);
}
/** In how many documents an item gets less than what it needs, with the real number and with others */
const short = { real: 0, other: 0 };
for (const [i, [shared, source]] of samples.entries()) {
  const [tokens, links, html, drawn, changed] = JSON.parse(lines[i] ?? '') as [
    tokens: Row[],
    links: [string, string, string | null][],
    html: string,
    drawn: boolean,
    changed: boolean,
  ];
  units.shared = shared;
  const real = i < documents.length;
  const name = `${String(shared)} ${JSON.stringify(source)}`;
  const { Lexer, parse } = real ? stock : marked;
  assert.deepStrictEqual([tokens, sorted(links)], read(source, Lexer), name);
  assert.equal(html, encode(parse(source, { async: false })), name);
  tokens.forEach(visit);
  if (changed) short[real ? 'real' : 'other']++;
  if (!real) continue;
  // The stream has to notice each item that draws on it. Then it calls the lexer a second time.
  const stream = createIncrementalLexer();
  stream.write(source);
  assert.equal(stream.stats.lexCalls === 2, drawn, name);
}
// Every kind of token has to be there, or the comparison says nothing about it.
assert.equal(kinds.size, 25);
for (const [kind, n] of kinds) assert.ok(n >= 20, kind);
assert.ok(short.real >= count / 100 && short.other === scarce.length / 2, JSON.stringify(short));
const total = [...kinds.values()].reduce((a, b) => a + b, 0);
console.log(
  `The Lean model of Marked reads ${String(samples.length)} documents like Marked, ` +
    `with ${String(total)} tokens of ${String(kinds.size)} kinds. In ${String(short.other)} of them ` +
    'an item has exactly one unit less than it needs for the lookahead.',
);
