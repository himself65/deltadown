// node test/table-edges.ts [uint32-seed] [stream-count]
// Compare the entire TokensList, including links, against the full source so far.
// Keep one history per stream, checking it again after all subsequent writes and reset.
import assert from 'node:assert/strict';
import { marked, type TokensList } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

const seed = Number(process.argv[2] ?? 6181705);
const count = Number(process.argv[3] ?? 1000);
assert.ok(Number.isInteger(seed) && seed > 0 && seed <= 0xffffffff);
assert.ok(Number.isSafeInteger(count) && count >= 0);

function generator(state: number) {
  return (bound: number) => {
    state = Math.imul(state, 1103515245) + 12345;
    return Math.floor(((state >>> 0) / 4294967296) * bound);
  };
}
const generate = generator(seed);
const cuts = generator(seed ^ 0xf918931b);
function choose<T>(options: T[]): T {
  const item = options[generate(options.length)];
  assert.ok(item !== undefined);
  return item;
}

const whitespace = ['', ' ', '  ', '\t', '\v', '\f', '\u00a0', '\ufeff', '\u3000'];
const payloads = [
  '',
  '0',
  '-0.99',
  '9:22',
  'A!!',
  '猫',
  '\u0000',
  '\ud801',
  '\udc02',
  '🧑🏾‍💻',
  '\u0301',
  '&#65;',
  '&#x26;',
  '&#x1F639;',
  '&#124;',
  '&#x3C;a>',
  '&nbsp;',
  'www.example.org',
  'WWW.EXAMPLE.ORG',
  'https://route.test/x',
  'me+label@example.org',
  'mailto:person@example.org',
  'a(q)z',
  '[x]',
  '[X][]',
  '[t][x]',
  '![t][id]',
  '[a](d)',
  '[x](a_(b) "title")',
  'a ***b***',
  '*x',
  'x*',
  '\\*a',
  '_t_',
  '~~del~~',
  '`a`',
  '``b`c``',
  '`a\\|b`',
  '\\',
  '\\\\',
  'a|b',
  'a\\|b',
  '|||',
];
const interrupts = [
  '',
  ' ',
  '\t',
  '\u00a0',
  '\u2028',
  '\u2029',
  '    x',
  '\tcode',
  '  \tx',
  '  > x',
  '#',
  ' ###',
  '####### t',
  '---',
  '___',
  '***',
  '  * * *',
  '--',
  '1.',
  '1) x',
  '1.\tx',
  '2. x',
  ' - x',
  ' + x',
  '* [x] done',
  '[a]: /ref',
  '~~~',
  '```',
  '````lang',
  '```code`',
  '| end |',
  '   |',
  '|---|:---:|',
  'text\u2028more',
  'a\u2029b',
  '<em>',
  '<a href="/path">',
  '</a>',
  '<pre>',
  '<div>',
  '<!--',
  '<?xml',
  '<![CDATA[',
  '<script>',
];
const endings = [
  '',
  '\n',
  '\n\n# After',
  '\n\n[x]: /late "title"\n\n[x]',
  '\n\n[id]: /new\n[x]: /dupe',
  '\n\nwww.example.org\n\n</a>\n\nwww.example.org',
  '\n\n[long\n\nlabel]: /dest',
];

let streams = 0;
let prefixes = 0;
let tables = 0;
let recoveries = 0;
function replay(chunks: string[]) {
  const stream = createIncrementalLexer();
  const history: { actual: TokensList; expected: TokensList }[] = [];
  let input = '';
  try {
    for (const chunk of chunks) {
      input += chunk;
      const expected = marked.lexer(input);
      const actual = stream.write(chunk);
      assert.deepStrictEqual(actual, expected);
      history.push({ actual, expected });
      prefixes++;
    }
    tables += stream.stats.tables;
    recoveries += stream.stats.fallback;
    assert.deepStrictEqual(stream.end(), marked.lexer(input));
    stream.reset();
    assert.deepStrictEqual(stream.end(), marked.lexer(''));
    for (const { actual, expected } of history) assert.deepStrictEqual(actual, expected);
    streams++;
  } catch (error) {
    console.error(JSON.stringify({ seed, streams, input, chunks, stats: stream.stats }));
    throw error;
  }
}

const header = '| Left | Right |\n| :--- | ---: |\n';
for (let slashes = 0; slashes < 10; slashes++) {
  const s = '\\'.repeat(slashes);
  for (const body of [`x${s}|b|c`, `| ${s}| d |`, `| \`x${s}|b\` | c |`, `${s}|`, `p|q|${s}|`]) {
    replay([`${header}start|ok\n`, ...body.split(''), '\r', '\n', 'end|ok', '\n\n# After']);
  }
}
for (const line of interrupts) {
  replay([header, 'start|ok\n', ...line.split(''), '\n', 'next|ok\n', '\nEnd']);
}

function generateRow(width: number) {
  const cells = Array.from({ length: 1 + generate(width + 2) }, () => {
    const payload =
      generate(4) === 0
        ? `${choose(payloads) + '\\'.repeat(generate(8))}|${choose(payloads)}`
        : choose(payloads);
    return choose(whitespace) + payload + choose(whitespace);
  });
  return choose(['', '|', ' |']) + cells.join('|') + choose(['', '|', ' |']);
}

for (let i = 0; i < count; i++) {
  const width = 1 + generate(6);
  const eol = choose(['\n', '\r', '\r\n']);
  const lead = choose(['', '[x]: /one\n\n', '[id]: /two\n[x]: /one "x"\n\n', '# Before\n\n']);
  const names = Array.from({ length: width }, () => choose(['a', '*b*', '[x]', 'a\\|b', '猫']));
  const align = Array.from({ length: width }, () => choose(['---', ':-', '--:', ':-:']));
  const head = `${lead}|${names.join('|')}|${eol}|${align.join('|')}|${eol}`;
  const rows = Array.from({ length: 1 + generate(4) }, () => generateRow(width));
  if (generate(2)) rows.splice(generate(rows.length + 1), 0, choose(interrupts));
  let rest = rows.join(eol) + choose(endings);
  const chunks = [];
  if (i % 4 === 0) rest = head + rest;
  else chunks.push(head);
  while (rest) {
    const n = 1 + cuts(4 + (i % 22));
    chunks.push(rest.slice(0, n));
    rest = rest.slice(n);
  }
  replay(chunks);
}
assert.ok(tables > 0);
console.log(JSON.stringify({ seed, count, streams, prefixes, tables, recoveries }));
