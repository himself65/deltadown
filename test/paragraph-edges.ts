// node test/paragraph-edges.ts [uint32-seed] [stream-count]
import assert from 'node:assert/strict';
import { Marked, marked, type TokensList } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { tokenAt } from './tokens.ts';

const seed = Number(process.argv[2] ?? 2065);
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
      assert.equal(stream.end(), actual);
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
    return history;
  } catch (error) {
    console.error(JSON.stringify({ seed, streams, input, chunks, stats: stream.stats }));
    throw error;
  }
}

const table = 'a|b\n---|---\n1|2';
const tasks = '- [x] first\n- [ ] second';
const formatted = 'A **bold** and _em_ ';
const mixed = replay([
  formatted,
  `tail\n\n${table}`,
  '\n3|4',
  `\n\n${tasks}`,
  `\n\n${formatted}`,
  'end\n\n# H',
]);
for (const key of ['actual', 'rendered'] as const) {
  const closed = mixed[1]?.[key];
  assert.ok(closed);
  const row = tokenAt(closed, 2, 'table').rows[0];
  assert.ok(row);
  for (const later of mixed.slice(2)) {
    assert.equal(later[key][0], closed[0]);
    assert.equal(tokenAt(later[key], 2, 'table').rows[0], row);
  }
}

// The marker can open in the old snapshot and change how either side of
// the blank line is parsed. A split definition can invalidate both sides.
replay(['Open *left', ' right*\n\nNext']);
replay(['Visit Ww', 'W.example.org\n\nNext']);
replay([formatted, ' <a href="/">', 'more\n\nwww.example.org', '\n\n</a>']);
replay([formatted, '[id]', ' text\n\n[id]', ': /late']);
replay([formatted, 'final\r', '\n\r', '\nNext']);

// Run the transition both within one write and split at every UTF-16 boundary.
for (const rest of [
  `tail  \n\n${tasks}`,
  `👩🏽‍💻\t\r\n\r\n${table}`,
  'tail\\\n\n> quote',
  'tail\n---\n\nNext',
  ' | b\n---|---\n1|2\n\nNext',
  ' [id]\n\n[id]: /late "title"\n\n[id]',
  ' <a href="/link">\n\nwww.example.org\n\n</a>\n\nwww.example.org',
  ' <code>\n\n& < >\n\n</code>',
  'tail\n\n~~~md\n\nA **b**\n~~~',
]) {
  for (const head of ['Plain', formatted]) {
    replay([head, rest]);
    replay([head, ...rest.split('')]);
  }
}

for (let i = 0; i < count; i++) {
  const lead = pick('', '', '# H\n\n', '[id]: /early\n\n', `${tasks}\n\n`, `${table}\n\n`);
  const start = pick('Word', '猫', '𝒜', 'Ww', formatted, 'See [x](a_(b)) ', 'One ~two~ ');
  const pending = pick('abc', ' more', ' *open', ' [x', ' <a', ' [id]', ' www', '\ud83d');
  const tail = pick('abc', '。', 'w.test', '.org', ']', '](/u)', '>', '*', '\udc69', '\\');
  const pad = pick('', '', ' ', '  ', '\t', ' \t', '\u00a0', '\u2028');
  const eol = pick('\n', '\r', '\r\n');
  const gap = i % 2 ? '\n\n' : eol + pick('', ' ', '\t', '---', '===', eol) + eol;
  const next = pick(formatted, table, tasks, 'www.test.org', '<pre>', '> q', '[id]', '    code');
  const end = pick('end', ': /late', '\n===', '\n\n[id]: /late', `\n\n${formatted}`);
  // Keep most blank lines and the following block in the same write.
  const transition = tail + pad + gap + next;
  const cut = i % 4 ? transition.length : tail.length + pad.length + 1;
  replay([lead + start, pending, transition.slice(0, cut), transition.slice(cut) + end]);
}
console.log(JSON.stringify({ seed, count, streams, prefixes }));
