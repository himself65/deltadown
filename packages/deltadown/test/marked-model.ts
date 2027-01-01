// Marked and the Lean model of its lexer read the same documents. The theorems about Marked in
// proofs/Incremental/Marked are theorems about this model.
//
// Usage: node test/marked-model.ts [seed] [documents per alphabet] [pieces per document]
// With SPECS=1 it also reads the examples of CommonMark and GFM, which it downloads.
import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { Lexer, type Token, type Tokens } from 'marked';
import { loadExamples } from './examples.ts';
import { page } from './samples.ts';

/** Short alphabets, so that rules meet each other often. */
const alphabets: Record<string, string[]> = {
  lists: [
    ...['- ', '- ', '1. ', '* ', '2. ', '10) ', '-', '+ ', '> ', ' ', '  ', '   ', '    '],
    ...['\n', '\n', '\n', '\n\n', 'a', 'b'],
  ],
  tabs: [
    '\t',
    '\t',
    '- ',
    '> ',
    '>',
    '\n',
    '\n',
    '\n\n',
    'a',
    'b',
    ' ',
    '  ',
    '```',
    '|',
    '-',
    '1. ',
  ],
  quotes: [
    ...['> ', '>', '>> ', '\n', '\n', '\n\n', 'a', '- ', '1. ', '  ', '    ', '```', '# '],
    ...['---', '===', '<b>', '[a]: b', 'x'],
  ],
  tables: [
    ...['|', '|', '-', '-', '--', ':', 'a', 'b', '\n', '\n', '\n\n', ' ', '  ', '    ', '\\'],
    ...['- ', '> ', '`', '=', '|a|b|\n|-|-|\n', 'a\n-|\n', '|a|\n|:-:|\n', '|-|', '\n|'],
  ],
  definitions: [
    ...['[a]', ':', ' ', '\n', '\n\n', 'b', '"', "'", '(', ')', '<', '>', '\\', '[', ']'],
    ...['- ', '> ', 'x', '  ', '[b]: c', '=\n', '\t'],
  ],
  blocksOfHtml: [
    ...['<div>', '</div>', '<pre>', '</pre>', '<Pre>', '<!--', '-->', '<?', '?>', '<!A', '>'],
    ...['<![CDATA[', ']]>', '\n', '\n', '\n\n', 'a', ' ', '    ', '- ', '> ', '<a href="x">'],
    ...['<b', '<script>', '</script>', '<br/>', '='],
  ],
  fences: [
    ...['```', '~~~', '````', '`', '~', '\n', '\n', '\n\n', 'a', ' ', '  ', '    ', '\t', '- '],
    ...['1. ', '> ', 'js', '[x]: y'],
  ],
  tasks: [
    ...['- [ ] ', '- [x] ', '[ ] ', '[x]', 'X', '\n', '\n', '\n\n', 'a', '  ', '    ', '- '],
    ...['1. ', '> ', '# ', '```', '\t', '\u00a0', '|-|', '|a|\n'],
  ],
  headings: [
    ...['# ', '## ', '#', '=', '-', '---', '***', '_', '\n', '\n', '\n\n', 'a', 'b', ' ', '  '],
    ...['    ', '\t', '- ', '> ', '[a]: b\n', ':', '|'],
  ],
  emphasis: [
    ...['*', '*', '**', '***', '_', '__', '~', '~~', '*a*', '_b_', 'a', 'b', '1', ' ', '\n', '.'],
    ...['(', '-', 'é', '😀', '“', '\u00a0'],
  ],
  links: [
    ...['[', '[', ']', ']', '(', ')', '](', '](u)', '[]', '[a]', '[a](b)', '[b][a]', '!', '!['],
    ...['a', 'b', '/u', '(t)', '\\', '`', '``', '<', '>', '<b>', ' ', '"', "'", '*', '\n'],
  ],
  references: [
    ...['[a]', '[b]', '[A]', '[a b]', '[ß]', '[*a*]', '[a][b]', '![a]', '[', ']', '[]', '!'],
    ...['[a]: /u\n\n', '[b]: <x y> "t"\n\n', '[a*]: /v\n\n', '[ a\tb ]: /w\n\n', '[ẞ]: /s\n\n'],
    ...['\\', '\\[', '\\]', '*', '**', '_', '(', '(x)', '`', '<a>', 'a', ' '],
  ],
  code: [
    ...['`', '`', '``', '```', '\\', '\\`', 'a', ' ', '\n', '*', '**', '_', '[', ']', '(b)'],
    ...['](c)', '<', '<b>', '>', '&'],
  ],
  html: [
    ...['<a ', '<a href="x">', '</a>', '<b>', '</b', '<pre>', '</pre>', '<code>', '</code >'],
    ...['<KBD>', '<script ', '<!--', '-->', '<!-->', '<?', '?>', '<!X', '<![CDATA[', ']]>'],
    ...['<', '>', '/>', ' a="b"', " c='>'", ' d=e', "='", '"', 'x', '\n', '*', '**', '_', '&'],
    ...['&#65;', '&amp;', 'http://a.b', '[x](y)'],
  ],
  addresses: [
    ...['http://', 'https://', 'HTTP://', 'ftp://', 'www.', 'mailto:', 'xmpp:', 'a@b.co', 'b.c'],
    ...['a', 'é', '1', '.', '_', '-', '+', '/', '/r', '@', ')', '(', ']', '[', '<', '>', '?', '!'],
    ...[';', ':', ',', '"', '&', '&amp;', '\\', '\\_', '\\.', '*', '~', ' ', '\n', '  \n'],
  ],
  entities: [
    ...['&', '#', '&#', '&#x', '&#X', '1', '35;', '0', '4', 'f', 'g', ';', '&#38;', '&#0;'],
    ...['&#x1F600;', '&#xD800;', '&#9999999;', '&lt;', 'amp;', '_x;', 'a', ' ', '*', '`', '\\'],
    ...['<code>', '</code>'],
  ],
  mixed: [
    ...['*', '**', '_', '~~', '`', '\\', '[', ']', '](u)', '!', '[a]', '[a]: u\n\n', '<b>'],
    ...['</b>', '<http://a>', '<m@n.o>', 'http://x.y', 'z@w.v', '&#42;', 'a', '“', '😀', '.'],
    ...['(', ')', ' ', '\n', '  \n', '\r\n', '\r', '\f', '\u2028', '|', '- ', '> ', '# '],
  ],
};

const [seed = 1, count = 1000, most = 14] = process.argv.slice(2).map(Number);
let state = seed;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
const documents = [page];
for (const pieces of Object.values(alphabets))
  for (let i = 0; i < count; i++)
    documents.push(
      Array.from({ length: 1 + random(most) }, () => pieces[random(pieces.length)]).join(''),
    );
const specs = process.env.SPECS === '1' ? await loadExamples() : [];
for (const { examples } of specs) documents.push(...examples.map(({ markdown }) => markdown));

// Lean has no half of a surrogate pair in its strings, so both sides write another character.
const encode = (text: string) =>
  text.replace(/[\ud800-\udfff]/g, (unit) => String.fromCodePoint(0x100000 + unit.charCodeAt(0)));
const option = (text: string | null | undefined) =>
  text === undefined || text === null ? null : encode(text);

const fold = (c: string) => (c === 'ı' ? c : c.toLowerCase().toUpperCase().toLowerCase());

// What the theorems assume about the tables: `Unicode.Sound` in proofs/Incremental/Marked/Ascii.lean.
for (let c = 0; c < 128; c++) {
  const text = String.fromCharCode(c);
  const letter = /[A-Za-z]/.test(text);
  assert.equal(/\p{L}/u.test(text), letter);
  assert.equal(/\p{N}/u.test(text), /[0-9]/.test(text));
  assert.ok(!/[\p{M}\p{Cf}]/u.test(text));
  assert.equal(/[\p{P}\p{S}]/u.test(text), /[!-/:-@[-`{-~]/.test(text));
  assert.equal(fold(text), letter ? String.fromCharCode(c | 32) : text);
}
for (let c = 0; c <= 0x10ffff; c++) {
  const text = String.fromCodePoint(c);
  if (/[\p{L}\p{N}]/u.test(text)) assert.ok(!/[\p{P}\p{S}\s]/u.test(text));
}

/** The classes of Unicode that Marked uses, for the characters in the documents. */
function tables() {
  const ascii = Array.from({ length: 128 }, (_, i) => String.fromCharCode(i));
  const points = [...new Set([...ascii, ...documents.flatMap((text) => Array.from(text))])];
  const units = [...new Set([...ascii, ...documents.flatMap((text) => text.split(''))])];
  const all = (rule: RegExp) => points.filter((c) => rule.test(c)).map((c) => c.codePointAt(0));
  return {
    letter: all(/\p{L}/u),
    mark: all(/\p{M}/u),
    number: all(/\p{N}/u),
    punctuation: all(/\p{P}/u),
    symbol: all(/\p{S}/u),
    format: all(/\p{Cf}/u),
    fold: units.filter((c) => fold(c) !== c).map((c) => [c.charCodeAt(0), encode(fold(c))]),
  };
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
function read(source: string) {
  const lexer = new Lexer();
  lexer.blockTokens(source.replace(/\r\n|\r/g, '\n'), lexer.tokens);
  const jobs = new Map(lexer.inlineQueue.map(({ src, tokens }) => [tokens, src]));
  for (const { src, tokens } of lexer.inlineQueue) {
    lexer.state.inRawBlock = false;
    lexer.state.inLink = false;
    lexer.inlineTokens(src, tokens);
  }
  assert.deepStrictEqual(lexer.tokens, new Lexer().lex(source));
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
function model(part: string[]): Promise<string[]> {
  const input = [tables(), ...part.map((text) => encode(text.replace(/\r\n|\r/g, '\n')))];
  return new Promise((resolve, reject) => {
    const child = execFile(
      'lake',
      ['env', 'lean', '-DwarningAsError=true', '--run', 'MarkedVectors.lean'],
      {
        cwd: new URL('../proofs/', import.meta.url),
        encoding: 'utf8',
        maxBuffer: 1024 * 1024 * 1024,
      },
      (error, stdout) => {
        if (error) reject(new Error('The model stopped', { cause: error }));
        else resolve(stdout.trimEnd().split('\n'));
      },
    );
    child.stdin?.end(`${input.map((value) => JSON.stringify(value)).join('\n')}\n`);
  });
}

const half = Math.ceil(documents.length / 2);
const answers = await Promise.all([model(documents.slice(0, half)), model(documents.slice(half))]);
const lines = answers.flat();
assert.equal(lines.length, documents.length);
const kinds = new Map<string, number>();
function visit([, [kind], children]: Row) {
  kinds.set(String(kind), (kinds.get(String(kind)) ?? 0) + 1);
  children.forEach(visit);
}
for (const [i, source] of documents.entries()) {
  const [tokens, links] = JSON.parse(lines[i] ?? '') as [Row[], [string, string, string | null][]];
  assert.deepStrictEqual([tokens, sorted(links)], read(source), JSON.stringify(source));
  tokens.forEach(visit);
}
// Every kind of token has to be there, or the comparison says nothing about it.
assert.equal(kinds.size, 25);
for (const [kind, n] of kinds) assert.ok(n >= 20, kind);
const total = [...kinds.values()].reduce((a, b) => a + b, 0);
console.log(
  `The Lean model of Marked reads ${String(documents.length)} documents like Marked, ` +
    `with ${String(total)} tokens of ${String(kinds.size)} kinds.`,
);
