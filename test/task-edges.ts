// node test/task-edges.ts
import assert from 'node:assert/strict';
import { Marked, marked, type TokensList } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

let streams = 0;
let prefixes = 0;

function replay(chunks: string[]) {
  const tokens = createIncrementalLexer();
  const renderer = createIncrementalLexer();
  const parser = new Marked(renderer.extension);
  const history: { actual: TokensList; rendered: TokensList; expected: TokensList }[] = [];
  let input = '';
  try {
    for (const chunk of chunks) {
      input += chunk;
      const expected = marked.lexer(input);
      const actual = tokens.write(chunk);
      assert.deepStrictEqual(actual, expected);
      assert.equal(parser.parse(input), marked.parse(input));
      const rendered = renderer.end();
      assert.deepStrictEqual(rendered, expected);
      history.push({ actual, rendered, expected });
      prefixes++;
    }
    tokens.reset();
    renderer.reset();
    // Converting a tight list to paragraphs must leave prior snapshots intact.
    for (const { actual, rendered, expected } of history) {
      assert.deepStrictEqual(actual, expected);
      assert.deepStrictEqual(rendered, expected);
    }
    streams++;
  } catch (error) {
    console.error(JSON.stringify({ streams, input, chunks, stats: tokens.stats }));
    throw error;
  }
}

for (const bullet of ['-', '*', '+']) {
  for (const eol of ['\n', '\r', '\r\n']) {
    for (const gap of [eol, eol + eol]) {
      const first = `${bullet} [x] One${gap}${bullet} [ ] Two`;
      // The next gap may change the shape of every item. Split CRLF,
      // each checkbox delimiter and the UTF-16 units of the task text.
      for (const next of [eol, eol + eol, eol.repeat(3), `${eol} \t${eol}`]) {
        const third = `${next}${bullet} [X] 𝒜e\u0301猫`;
        const fourth = `${gap}${bullet} [ ] Four`;
        replay([first, ...third.split(''), fourth, eol, eol, 'End']);
        replay(['## Tasks', eol + eol + first, third, ...fourth.split(''), ' ', 'more']);
      }

      for (const sibling of [
        `${bullet} plain`,
        `${bullet} [x]  extra`,
        `${bullet} [X]\ttab`,
        `${bullet} [ ]\u00a0space`,
        `${bullet} [x]word`,
        `${bullet} \\[x] escaped`,
        `${bullet} [x\\] escaped`,
        `${bullet} [x] child  `,
        ` ${bullet} [x] indent`,
        `  ${bullet} [x] nested`,
        `    ${bullet} [x] code`,
        `\t${bullet} [ ] tab`,
        `${bullet} ${bullet} ${bullet}`,
        '1. [ ] ordered',
        '2) [x] next',
        '---',
        '> [x] quoted',
        '~~~text',
      ]) {
        replay([first, gap, ...sibling.split(''), gap, `${bullet} [ ] Final`]);
      }

      const lead = `See [id]${eol}${eol}`;
      const later = `${eol}${eol}[id]: /late "title"`;
      replay([lead, first, gap, `${bullet} [x] See [id]`, ...later.split('')]);
      replay([first, gap, `${bullet} [`, 'x', ']', ': /inside', gap, 'See [x]']);
      replay([`[open${eol}${eol}`, first, gap, `${bullet} [ `, ']', ': /target']);
      replay([`[id]: /first${eol}${eol}`, first, gap, `${bullet} [ ] [id]`, later]);
    }
  }
}

// A task-shaped line in a container or fence has a different block context.
for (const [open, indent, close] of [
  ['> Intro\n>\n', '> ', '\n\nEnd'],
  ['1. Parent\n', '   ', '\n2. Next'],
  ['- Parent\n', '  ', '\n- Next'],
  ['~~~md\n', '', '\n~~~\n\nAfter'],
  ['<pre>\n', '', '\n</pre>\n\nAfter'],
] as const) {
  const body = ['- [x] A', '- [ ] B', '', '- [X] C'].map((line) => indent + line).join('\n');
  replay([open, ...body.split(''), close]);
}
console.log(JSON.stringify({ streams, prefixes }));
