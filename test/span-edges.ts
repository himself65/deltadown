// node test/span-edges.ts [uint32-seed] [stream-count]
import assert from 'node:assert/strict';
import { Marked, marked, type TokensList } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

const seed = Number(process.argv[2] ?? 572983);
const count = Number(process.argv[3] ?? 1000);
assert.ok(Number.isInteger(seed) && seed >= 0 && seed <= 0xffffffff);
assert.ok(Number.isSafeInteger(count) && count >= 0);

let state = seed;
function random(n: number) {
  state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
  return Math.floor((state / 2 ** 32) * n);
}
function pick(...values: string[]) {
  const value = values[random(values.length)];
  assert.ok(value !== undefined);
  return value;
}

let streams = 0;
let prefixes = 0;
function replay(chunks: string[]) {
  const stream = createIncrementalLexer();
  const renderer = createIncrementalLexer();
  const parser = new Marked(renderer.extension);
  const history: { actual: TokensList; rendered: TokensList; expected: TokensList }[] = [];
  let input = '';
  try {
    for (const chunk of chunks) {
      input += chunk;
      const expected = marked.lexer(input);
      const actual = stream.write(chunk);
      assert.deepStrictEqual(actual, expected);
      assert.equal(parser.parse(input), marked.parse(input));
      const rendered = renderer.end();
      assert.deepStrictEqual(rendered, expected);
      history.push({ actual, rendered, expected });
      prefixes++;
    }
    stream.reset();
    renderer.reset();
    for (const { actual, rendered, expected } of history) {
      assert.deepStrictEqual(actual, expected);
      assert.deepStrictEqual(rendered, expected);
    }
    streams++;
  } catch (error) {
    console.error(JSON.stringify({ seed, streams, input, chunks, stats: stream.stats }));
    throw error;
  }
}

// Try both a complete line and every UTF-16 prefix. Trailing spaces, masks
// and closing markers can change the interpretation of earlier characters.
for (const source of [
  'Take **two** and *one* then ~~skip~~ `three` [the rest](/v/2).',
  'Read *two words* in ~~one~~ **go**  \n\n## New heading ##\n\nEnd',
  'Read **all**. Then *é*_*字*~5~6 **now**\n===',
  'See **bold**![_link_](/a) [id]\n\n[id]: /late "title"',
  'See [**x**](a_(b)) and [www.example.org](/path?a=1&b=2)',
  'Use *a* ``b ` c`` and `  code  ` `   ` \\*x* &amp; &#42;',
  'Try ***abc*** *a**b* _c_d_ ~~e~~~f~ ~~ g ~~',
  'Write **x** WwW.example.org/*a* +a_b@example.org. <b>hi</b>',
  '树 **👩🏿‍💻** *a\u0301* ~~𝒜~~　**z**\r\n\r\n## 新段落\r\n',
  '## Heading ###\n\nItem **x** | *y*\n---|---\na|b',
  '###### Title\t###   \n\n####### Over\n\n#No space',
  '## Heading \\#\n\nA *b* and [ID]\n\n[id]: /target',
]) {
  replay([source]);
  replay(source.split(''));
}

const simple = ['**sample**', '*a phrase*', '~~old~~', '`run`', '[two words](/page/3)'];
const tricky = [
  '**',
  '*',
  '~~~',
  '_a_',
  ' **a b**',
  '\\*',
  '\u0301',
  '🐝',
  '树',
  '`x``',
  ' &amp;',
  'www.example.org',
  'me@example.org',
  'https://example.org/',
  '<a>',
  '[id]',
  '[a](b(c))',
  '![img](/x)',
  '  ',
  '\t',
  '\u00a0',
  '#',
  '\n---',
  '\r\n\r\n## Next',
];
for (let i = 0; i < count; i++) {
  const start = pick('Read ', 'Text ', '## Heading\n\nRead ', '### ', '字 ', 'Lead **ok** ');
  const left = pick(...simple);
  const middle = i % 2 ? pick(...tricky) : pick(...simple);
  const gap = pick(' ', ' and ', '. ', ', ', '', '！');
  const right = pick(...simple);
  const tail = pick('.', ' finish', '  ', '\n\nEnd', '\n\n[id]: /late', '\n\n# *Next*');
  const source = start + left + gap + middle + gap + right + tail;
  // Some writes see a whole line. Others split inside a prospective span
  // or finish it while starting the next block.
  const chunks = [];
  for (let j = 0; j < source.length; ) {
    const width = i % 3 ? 1 + random(25) : source.length;
    chunks.push(source.slice(j, j + width));
    j += width;
  }
  replay(chunks);
}
console.log(JSON.stringify({ seed, count, streams, prefixes }));
