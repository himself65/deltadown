import assert from 'node:assert/strict';
import { isDeepStrictEqual as eq } from 'node:util';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

const initial = Number(process.argv[2] ?? 1281);
const streams = Number(process.argv[3] ?? 800000);
assert.ok(Number.isInteger(initial) && initial > 0 && initial <= 0xffffffff);
assert.ok(Number.isSafeInteger(streams) && streams > 0);
let seed = initial;
let count = 0;

function pick(arr: readonly string[]) {
  seed ^= seed << 13;
  seed ^= seed >>> 17;
  seed ^= seed << 5;
  const value = arr[(seed >>> 0) % arr.length];
  assert.ok(value !== undefined);
  return value;
}

function check(chunks: readonly string[]) {
  let src = '';
  const before = [];
  const stream = createIncrementalLexer();
  for (const c of chunks) {
    src += c;
    const exp = marked.lexer(src);
    const curr = stream.write(c);
    if (!eq(curr, exp)) {
      console.log({ seed, src, chunks, stats: stream.stats, count });
      console.dir({ curr, exp }, { depth: 8 });
      process.exit(1);
    }
    ++count;
    before.push({ actual: curr, expected: exp });
  }
  for (const { actual, expected } of before)
    assert.deepStrictEqual(actual, expected, JSON.stringify(chunks));
}
const tab = ['A\n-:', 'A|B\n-|-', '|A|\n|-|', 'x   | \n :----|', 'x| y\n :-|---:', 'x\n--|'];
const rows = [
  'a',
  '\r',
  '-:',
  'A\n-',
  'A\n---',
  '[ ] a',
  '[x] a',
  '>>',
  '- [x] ',
  '    x',
  '># a',
  '**x**',
  '***',
  '+',
  '1.',
  '1. ',
  '-',
  '- ',
  '----',
  '---- ',
  '>',
  '\u00a0',
  '\u2028',
  '\u2029',
  '\u0000',
  '\ud800',
  '\udc00',
  '\v',
  '\f',
  '|',
  ' |',
  '\t',
  '  \t',
  '* ',
  '  |  ',
  '    ',
  ' ',
  '',
  '\x60\x60\x60',
  '~~~',
  '~~~~',
  '>\t\t',
  '* * *',
  '_ _ _',
  '- - -',
  '1)',
  '1) x',
  '2) x',
  '1.\t',
  '***x***',
  '===',
  '___',
  '\t  \t',
  '#',
  '###',
  '#######',
  '# x',
  '[a]',
  '[A](x)',
  '__[u](v)__',
  '[xx]: foo',
  '[y]: /',
  'www.x',
  '[',
  '[x]',
  ']',
  ':',
  '::',
  '| ###',
  'x |\n',
];
const blocks = [
  ...rows,
  ...tab,
  '\n> >\n>  - x\n> bar',
  '- \n\n -',
  ' >> > x\n- hi',
  '- a\n\n- b',
  '> - x\n> - b',
  '[a]: /u',
  '[a]: /u "foo"',
  '[x]: url\n\t',
  '[x]: url\n\t"foo"',
  '<x>',
  '<div>',
  '<A href=x>',
  '<!--\n\n-->',
  '\x60\x60\x60\n<\n\x60\x60\x60',
  '    <div>',
  '[a]: foo "x\n\ny"',
  '# A\n\n>>item',
];
const sep = [
  '\n',
  '\n',
  '\n',
  '\n\n',
  '\n\n',
  '\n\n',
  '\r',
  '\r\n',
  '\r\n\r\n',
  '\r\r',
  '\n  \n',
  '\n\t\n',
  '\n\n\n',
];
const inline = [
  '*x*',
  '**x**',
  '_x_',
  '__a__',
  '[foo](bar)',
  '![xxx](z)',
  '[A](foo___)',
  '[foo](http://x)',
  '[www.x](h)',
  '\x60x\x60',
  '\x60a**\x60',
  '\x60~~[x]\x60',
  '~x~',
  '~~x~~',
];
const tx = [
  'a',
  'b',
  'w',
  'u',
  'www.',
  'ftp://',
  'me@',
  'me@example',
  'm.co',
  'mailto:',
  'xmpp:',
  'www',
  '.',
  '-',
  '+',
  '\x60',
  '__',
  '~',
  '~~',
  '*',
  '**',
  '***',
  '\x60\x60',
  '[',
  ']',
  '!',
  '](',
  '(',
  ')',
  '[x]',
  '[~](x)',
  'a\t',
  '\v',
  '\f',
  '\u2028',
  '\u2029',
  '\u0000',
  '\ud800',
  '\udc00',
  ' ',
  '  ',
  ' \t ',
  '___@x.y',
  '_.a@b',
  'a@xx.',
  'A#',
  '!',
  ':',
  '@',
  '?',
  '<!',
  '\\',
  '&',
  '✨',
  '🌟',
  '🌈',
  '¿',
  '©',
];
function sequence(n: number, arr: readonly string[]) {
  let x = '';
  while (n-- > 0) x += pick(arr);
  return x;
}
for (let i = 0; i < streams; i++) {
  switch (i % 4) {
    case 0:
      check([
        `${pick(tab)}\n${pick(rows)}\n`,
        pick(rows),
        pick(sep) + pick(rows),
        pick(rows) + pick(sep) + pick(blocks),
      ]);
      break;
    case 1:
      check([`${pick(blocks)}\n\n${pick(rows)}`, pick(rows), pick(sep) + pick(blocks)]);
      break;
    case 2:
      check([
        `${pick(blocks)}\n${pick(blocks)}\n\n${pick(rows)}`,
        pick(sep) + pick(rows),
        pick(blocks),
      ]);
      break;
    case 3:
      check([
        `A ${pick(inline)} ${sequence(4, tx)}`,
        `${sequence(4, tx)} ${pick(inline)} `,
        sequence(2, tx),
      ]);
      break;
  }
  if (i % 200000 === 0) console.log({ i, count });
}
console.log({ initial, streams, count });
