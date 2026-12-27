// node test/list-edges.ts [uint32-seed] [stream-count]
import assert from 'node:assert/strict';
import { Marked, marked, type TokensList } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

const seed = Number(process.argv[2] ?? 1234);
const count = Number(process.argv[3] ?? 1000);
assert.ok(Number.isInteger(seed) && seed >= 0 && seed <= 0xffffffff);
assert.ok(Number.isSafeInteger(count) && count >= 0);

let state = seed;
function pick(...values: string[]) {
  state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
  const value = values[Math.floor((state / 2 ** 32) * values.length)];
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
    assert.deepStrictEqual(stream.end(), marked.lexer(input));
    stream.reset();
    renderer.reset();
    // This also catches a renderer or later write mutating a shared child.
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

const bullets = ['-', '+', '*', '0.', '1)', '02.', '999999999)', '1000000000.'];
const tasks = ['', '[ ] ', '[x] ', '[X]\t', '[x]  ', '[-] ', '[x]', '\\[x] '];
for (const bullet of bullets) {
  for (const task of tasks) {
    replay([
      `${bullet} first\n${bullet} `,
      ...task.split(''),
      'A',
      'bc',
      ' ',
      'tail',
      '\r',
      '\n',
      '- next',
    ]);
  }
}
// Force cuts across delimiters, URL prefixes, UTF-16 pairs and line endings.
for (const rest of [
  '  \n  next',
  '\t\n\n- next',
  ' WwW.example.org',
  '@example.org',
  ' [id]\n\n[id]: /late',
  ' \\*x\\*',
  ' &amp;',
  ' **b**',
  ' \u0301𝒜👩🏽‍💻',
  '\r\n  ---',
  '\n  ===',
  '\n  - - -',
  '\n  ~~~\n  x',
  '\n  | c |\n  |---|',
  '\n\n  > q',
  '\n  - inner',
]) {
  for (const prefix of ['- first\n- A', '1. outer\n   + [x] A', '- [ ] A', '- A\n\n- A']) {
    replay([prefix, 'bc', ...rest.split('')]);
  }
}

for (let i = 0; i < count; i++) {
  const bullet = pick(...bullets);
  const eol = pick('\n', '\r', '\r\n');
  const lead = pick('', '# H\n\n', '[id]\n\n', '[id]: /early\n\n', '- outer\n  ', '> ');
  const first = pick('', 'first', '[id]', '[ ] task', '*word*', 'a\\*', 'one\n\n  two');
  const before = first ? `${bullet} ${first}${eol}${pick('', '', eol)}` : '';
  const marker = pick(bullet, bullet, ...bullets, '\\-', '- -', '* *', '1\\.');
  const indent = pick('', '', ' ', '  ', '   ', '    ', '\t');
  const gap = pick(' ', ' ', '  ', '\t', ' \t', '     ', '\u00a0', '');
  const task = pick('', '', ...tasks);
  const start = pick('A', 'word', '猫', 'e\u0301', 'Δ', '𝒜', 'Ww', '9', '\\*', '[id]');
  const tail = pick('abc', ' more', '文。', 'Café', 'w.', 'x-2', '  ', '\t', '\u3000', '\ufeff');
  const interrupt = pick(
    ' more',
    '...',
    'example.org',
    '\\',
    '\\_',
    '*b*',
    '`c`',
    '<a>',
    '[id]',
    ' \u2028',
    '\ud83d',
    '\u0000',
    eol,
    `  ${eol}`,
    `${eol}  + nested`,
    `${eol}\tcode`,
    `${eol}${eol}${bullet} loose`,
  );
  const end = pick(
    '',
    'end',
    '\udc69',
    '  ',
    '\n---',
    '\n\n[id]: /late "title"',
    '\n\n- [id]: /nested',
  );
  // Keep half the inputs close to a tight list. The other half can invalidate
  // the list before, inside or after the marker and task box.
  const head =
    i % 2
      ? `${bullet} first${eol}${bullet} ${pick('', '[ ] ', '[x] ')}${pick('A', '猫', 'e\u0301', 'Ww')}`
      : lead + before + indent + marker + gap + task + start;
  replay([head, pick('b', 'w', 'é', ' more', '𝒜'), tail, interrupt, end]);
}
// Vary the evidence for a loose list independently of the next reference.
// In particular, receiving a local marker inside a nested fence must not
// hide a later definition which changes a completed sibling.
for (let i = 0; i < count; i++) {
  const lead = pick('Intro', '[id]', '[opening', '[id]: /early', 'See <a >x</a>', 'See <a >');
  const gap = pick('\n', '\n\n', '\n \n', '\n\n  detail\n');
  const kept = pick('one', '[id]', 'a <a >b', '[x] task', 'one\n  - child', 'one\n\n  text');
  const head = pick('[id]', '**bold**', '`word`', 'peer', 'www.', '[', '**', '[X] later');
  const next = pick('a', '](/v)', 'example.org', '\n  - nested', '\n\n- item', '\n  ~~~ts\n  ');
  const marker = pick('[k]: 1', '\\[k]: /x', ']: /x', 'x[1:]:', '\n\n[id]: /x', '');
  const close = pick('\n  ~~~', '\n\n- [x] task', '\n  - **third**', '\n  ~~~\n\nEnd', '');
  const rest = pick('\n\n[id]: /late', '\n\nNext', '\n\n[id]: /next "title"', '\n- end');
  const eol = pick('\n', '\r\n', '\r');
  replay(
    [`${lead}\n\n- ${kept}${gap}- ${head}`, next, marker, close, rest].map((text) =>
      text.replaceAll('\n', eol),
    ),
  );
}
// A settled inline run in the final ordinary item can be reused.
// Include cases that stop being eligible on the next write.
for (let i = 0; i < count; i++) {
  const prefix = pick('', 'Title\n\n', '[d]: x\n\n', '<a x> a\n\n');
  const marker = pick('- ', '* ', '+ ', '1. ', '2) ', '   - ');
  const first = pick('plain', '[x] task', 'www.example.org', '<a x> open', 'one\n  - nested');
  const gap = pick('\n', '\n\n', '\n  \n');
  const job = pick(
    '**Label**',
    '**说明：**',
    '[x](/u)',
    '`code`',
    'a *b*',
    '![image](u)',
    'Word **a**',
  );
  const tail = pick('first', '[d]', 'x', 'www.', 'a \\', 'b [x](u', '*test', '`open');
  const more = pick(' ', '  ', ' :', ' *a*', 'hello', 'a.b', '](u)', ' https://a.b', ' \t');
  const end = pick(
    'more',
    '\n\n[d]: /url',
    '\n  - item',
    '\n\n- next',
    '\n',
    '*',
    '`',
    ' <a x>open',
    '\u3000',
  );
  replay([`${prefix}${marker}${first}${gap}${marker}${job} ${tail}`, more, ' ', end, ' xyz']);
}
console.log(JSON.stringify({ seed, count, streams, prefixes }));
