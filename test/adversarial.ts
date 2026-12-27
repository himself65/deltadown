// node test/adversarial.ts [uint32-seed] [random-count]
// node test/adversarial.ts --chunks '["first","second"]'
import assert from 'node:assert/strict';
import { isDeepStrictEqual } from 'node:util';
import { marked, type TokensList } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

const lead = '# One\n\nA *small* prefix.\n\n## Two\n\n';
const header = '| Left | Right |\n| :--- | ---: |\n';
const rows = '| 1 | [row][id] |\n| 2 | **bold** |\n';
const code = '```';
const examples = {
  empty: '',
  breaks: ' \n\t\n\n\n\r\r\n   \r\n\t\n\n',
  crlf: 'a\r\nb\r\n---\r\n\r\n# title\rb\r\n@\r\r# Next\r',
  mixed: '\ufeff# title\n\n\0 a\u00a0全角｜\n\n**e\u0301** 👩🏾‍💻 and 🏳️‍🌈\n',
  raw: '    code a\n\n\tcode b\n\n\t\tcode c\n\nNext\n',
  continuation: 'x  \n\ty\n  z\n    still z\n\n\tnew\n',
  setext: 'Alpha\nBeta\nGamma\n  --- \t\nHeading\n=\n',
  retroactive: 'a\nb\nc\n--\n\n1. x\n   --\n\n> X\n> =\n',
  indentation: '  # Heading ###  \n\n  para\n   ---\n\n \tcode\n',
  thematic: '- a\n- b\n- - -\n---\n***\n\n___\n_ _ _\n',
  ordered: '8) a\n9) b\n\n    1. c\n    2. d\n\n10) e\n',
  task: '- [ ] a\n- [x] b\n\n  c\n\n  - [X] d\n    > e\n\n- f\n',
  loose: '* a\n  * b\n\n\n  * c\n\n  last\n\n* d\n',
  nested: '> > outer\n> lazy\n>\n> 1. a\n>\n>    b\n\n> end\n',
  quote: '> foo\nbar\n---\n\n> x\n\ny\n\n> # z\n',
  backticks: `${code} js\n# h\n\n[id]: /x\n\n${code}s\n${code} \n\nend`,
  tilde: '  ~~~~ lang\n  x\n\n~~~\ny\n  ~~~~~   \nend',
  tags: '<script>\n\nvar x = 1;\n\n</SCRIPT>\nnext\n\n<div x="y">\na\n\n</div>',
  comment: '<!-- a\n\n# x\n\n--> trailing\n\nend\n',
  cdata: '<![CDATA[\n\n[x]: /y\n\n]]>\n<?pi\n\n?>\n<!ABC foo>\n',
  inlineHTML: '<a href="x">\n\nhttp://example.org <b>[ref]</b>\n\n</a>\n',
  inline: 'foo **a *b* c** ~~strike~~ `x` ``a ` b`` &amp; [x](<a b> "t")',
  url: 'www.example.org/a_(b)).\n\nme@ex.org\n\n<https://example.org/q?a=1&b=2>',
  escape: '\\[id] \\**x** ![a][id] [b][] [id]\n\n[id]: /one\n[b]: /two',
  late: '[id] [ID][] [a][id] ![x][ID]\n\n# B\n\n---\n\n[id]: /one "hello"\n',
  repeated: '[id]\n\n[id]: /first\n\n## H\n\n[ID]: /second\n\n[id]',
  multiline: '[x][a b]\n\n[a\n  b]:\n  <url>\n  "title\n  text"\n',
  retroTitle: '[a]\n\n[a]: /dest\n"multi\nline" still text\n',
  quoteDef: '[id]\n\n## Heading\n\n> [id]: /target\n> "title"\n',
  listDef: '[id]\n\n- [id]: /one\n\n- [other]: /two\n\n[id]',
  keys: '[constructor] [__proto__]\n\n[constructor]: /c\n[__proto__]: /p',
  before: `[id]: /one\n\n# Here\n\n[id]\n\n${header}${rows}\n[id]`,
  table: `${header + rows}\n\nfinish`,
  tableStart: 'intro\nLeft | Right\n-- | --\n1 | 2\n3 | 4\n',
  tableNoEdge: 'a|b\n-|:-\nplain\na|b|c\n   |   |  \n\nend',
  tableNoPipes: 'a\n---\n|b|\n\na\n:---:\nb\n\n',
  tableCross: `${header + rows}\n[a][id]\n\n[id]: /dest "title"\n`,
  tableMerge: `${header + rows}a | b\n-- | --\nx | y\n`,
  tableCR: `${header + rows}\n${header}${rows}`.replaceAll('\n', '\r\n'),
  tableInQuote: `> ${(header + rows).trimEnd().replaceAll('\n', '\n> ')}\n>\n> end`,
  tableInList: `- List\n\n  ${(header + rows).trimEnd().replaceAll('\n', '\n  ')}\n\n- Next`,
  backslashes:
    header + Array.from({ length: 8 }, (_, n) => `| a${'\\'.repeat(n)}|b | c\\|d |\n`).join(''),
  cells: `${header}| \`a\\|b\` | [x](url "t") |\n| \`c|d\` | ~~ok~~ |\n| &amp; | 👨‍👧‍👦 |`,
  leadingTabs: `\tA|B\n\t-|:-\n\ta|b\n\n${header}${rows}\tstop\n`,
  codeAfterTable: `${header + rows + code}md\n${header}${rows}${code}\n`,
  nestedFence: `> ${code} js\n> a\n>\n> ${code}\n\n- ~~~\n  code\n  ~~~\n`,
  emptyCells: '||b||\n|--|--|--|\n|||\n| | | |\n|\n\n',
  colon: 'a | b\n :-- | ---:   \n   x| y \n---\n# end\n',
  overlong: 'A | B\n--- | ---\n |a|b|c|d|\nno delimiter\n\n',
};

const interrupts = [
  ' ',
  '\t',
  '    code',
  '  \tcode',
  '#',
  ' ## H',
  '#word',
  '-',
  '--',
  '---',
  '===',
  '- item',
  '    - nested',
  '* [x] task',
  '1. a',
  '2. b',
  '9999999999. c',
  '>',
  '> x',
  '  > quoted',
  '~~~',
  `${code}js`,
  `${code}a\``,
  '***',
  '- - -',
  '___',
  '<div>',
  '</div>',
  '<!--',
  '<p x="y">',
  '<?pi',
  '<script>',
  '<x>',
  '<![CDATA[',
  '[id]: /foo',
  '[id]',
  '[a][id]',
  'a | b',
  '| --- | --- |',
  'a\\|b',
  '中文|👩🏽‍💻',
];
const pieces = [
  'a\n',
  'b\n',
  'A\nB\n',
  '\n',
  '\n\n',
  '\r',
  '\r\n',
  '\r\n\r\n',
  '\n  \n',
  '  c\n',
  '\td\n',
  '1) item\n',
  '> a\n',
  '>\n',
  ' foo | bar \n',
  '---|---\n',
  header,
  rows,
  '[id]\n',
  '[ID]: /x\n',
  '\n[id]: /y "title"\n',
  '## H\n',
  '=\n',
  '&amp;',
  ' ~~',
  '*x*',
  '\\',
  '\u0000',
  '👩🏽‍💻',
  '[',
  ']',
  '>',
  '<',
  '|',
  '  ',
  '\t',
  `\n${code}\n`,
  '\n~~~\n',
  '<!--\n',
  '-->\n',
  '</script>\n',
  ']]>\n',
  ...interrupts.map((line) => `${line}\n`),
];

// Mulberry32. Keep independent chunking and document generators.
function generator(seed: number) {
  return (bound: number) => {
    seed = (seed + 0x6d2b79f5) | 0;
    let x = Math.imul(seed ^ (seed >>> 15), seed | 1);
    x ^= x + Math.imul(x ^ (x >>> 7), x | 61);
    return Math.floor((((x ^ (x >>> 14)) >>> 0) / 4294967296) * bound);
  };
}

function split(input: string, random: (bound: number) => number) {
  const chunks = [];
  let cursor = 0;
  while (cursor < input.length) {
    const size = 1 + random(17);
    chunks.push(input.slice(cursor, cursor + size));
    cursor += size;
  }
  return chunks;
}

type Failure = { i: number; stage: 'end' | 'write' } & (
  | { reason: 'links' | 'tokens'; actual: TokensList; expected: TokensList }
  | { reason: 'exception'; error: unknown }
);

let streams = 0;
let checks = 0;

// Run the full reader first. Comparing the objects directly preserves undefined
// fields, prototypes, nested tokens, and the non-index .links array property.
function check(chunks: readonly string[], count: boolean): Failure | undefined {
  const stream = createIncrementalLexer();
  let source = '';
  for (let i = 0; i <= chunks.length; i++) {
    const chunk = chunks[i];
    const final = chunk === undefined;
    if (!final) source += chunk;
    const expected = marked.lexer(source);
    if (count) checks++;
    try {
      const actual = final ? stream.end() : stream.write(chunk);
      if (!isDeepStrictEqual(actual, expected)) {
        const links = !isDeepStrictEqual(actual?.links, expected.links);
        return {
          stage: final ? 'end' : 'write',
          reason: links ? 'links' : 'tokens',
          i,
          actual,
          expected,
        };
      }
    } catch (error) {
      return { stage: final ? 'end' : 'write', reason: 'exception', i, error };
    }
  }
  return undefined;
}

// Try dropping entire chunks while preserving the earliest failure category.
// Report both the failing prefix and a smaller replay, since multiple
// independent bugs can share a category.
function run(name: string, chunks: readonly string[]) {
  streams++;
  const failure = check(chunks, true);
  if (!failure) return;
  const prefix = chunks.slice(0, failure.i + 1);
  let smaller = prefix;
  let reduced = failure;
  let budget = 100;
  for (let width = Math.ceil(prefix.length / 2); width > 0 && budget > 0; width >>= 1) {
    for (let i = 0; i + width <= smaller.length && budget > 0; ) {
      const attempt = smaller.slice(0, i).concat(smaller.slice(i + width));
      budget--;
      const result = check(attempt, false);
      if (result?.stage === failure.stage && result.reason === failure.reason) {
        smaller = attempt.slice(0, result.i + 1);
        reduced = result;
      } else {
        i += width;
      }
    }
  }
  console.error(
    JSON.stringify({ name, stage: failure.stage, reason: failure.reason, prefix, smaller }),
  );
  if (reduced.reason === 'exception') throw reduced.error;
  assert.deepStrictEqual(reduced.actual, reduced.expected);
  assert.fail('Token output changed after it was read');
}

const [arg, size] = process.argv.slice(2);
if (arg === '--chunks') {
  assert.ok(size, 'Pass a JSON array of strings after --chunks');
  const chunks: unknown = JSON.parse(size);
  assert.ok(Array.isArray(chunks) && chunks.every((c) => typeof c === 'string'));
  run('replay', chunks);
  console.log(JSON.stringify({ streams, checks }));
} else {
  const seed = Number(arg ?? 0x5eed019);
  const count = Number(size ?? 500);
  assert.ok(Number.isInteger(seed) && seed >= 0 && seed <= 0xffffffff);
  assert.ok(Number.isSafeInteger(count) && count >= 0);
  const random = generator(seed);
  const boundary = generator(seed ^ 0x3b00bf);
  for (const [name, input] of Object.entries(examples)) {
    // Intentionally split UTF-16 surrogate pairs, CRLF and Markdown delimiters.
    run(`${name}/units`, input.split(''));
    run(`${name}/mixed`, ['', ...split(`${lead + input}\n\nAfter\n`, boundary), '']);
  }
  const longTable = lead + header + rows.repeat(15);
  for (const line of interrupts) {
    run(`table/${line}`, [longTable, ...`${line}\n`.split(''), 'a | b\n', '\nend']);
  }
  for (let index = 0; index < count; index++) {
    const start = ['', lead, lead + header + rows, `[id]\n\n${lead}`][index % 4];
    assert.ok(start !== undefined);
    const input = Array.from({ length: 6 + random(30) }, () => {
      const part = pieces[random(pieces.length)];
      assert.ok(part !== undefined);
      return part;
    }).join('');
    run(`random/${index}`, [start, ...split(input, boundary)]);
  }
  console.log(JSON.stringify({ seed, count, streams, checks }));
}
