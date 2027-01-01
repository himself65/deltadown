import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, marked, type Token, type Tokens, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

type Rests = [text: string, visible: boolean][];
type Law =
  | { law: 'fence'; header: string; run: string; inners: [string, string][]; rests: Rests }
  | {
      law: 'prose';
      lines: [line: string, [text: string, [whole: boolean, [gap: boolean, flush: boolean]]]][];
      other: [text: string, pipe: boolean][];
      rests: Rests;
    }
  | { law: 'lead'; texts: [gap: string, below: string][] }
  | {
      law: 'table';
      header: string;
      bodies: [body: string, [rows: string[], [known: boolean, gap: boolean]]][];
      rests: Rests;
    };

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'QuickVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    maxBuffer: 32 * 1024 * 1024,
  },
);

const inputs = {
  ...{ fence: 0, prose: 0, items: 0, lead: 0 },
  ...{ table: 0, gaps: 0, other: 0, pipes: 0, splits: 0 },
};
const rule = Lexer.rules.block.gfm.table;
const space: Token = { type: 'space', raw: '\n\n' };

function check(source: string, expected: Token[]) {
  const actual = marked.lexer(source);
  assert.deepStrictEqual([...actual], expected, JSON.stringify(source));
  assert.equal(Object.keys(actual.links).length, 0);
}

/** What Marked reads in an item, which can be in a quote. */
function itemTokens(text: string, quoted: boolean): TokensList {
  const lexer = new Lexer();
  lexer.state.top = false;
  lexer.state.inBlockquote = quoted;
  return lexer.lex(text);
}
const inItem = (text: string, quoted: boolean): Token[] => [...itemTokens(text, quoted)];

/** Blank lines at the start are one token, and the text below them is a new input. */
function checkLead(gap: string, below: string, lex: (text: string) => TokensList) {
  const whole = lex(gap + below);
  const alone = lex(below);
  const shown = [{ type: 'space', raw: gap }, ...alone];
  assert.deepStrictEqual([...whole], shown, JSON.stringify([gap, below]));
  assert.deepStrictEqual(whole.links, alone.links);
  inputs.lead++;
}

/** In an item the same lines are a text. Marked has another rule for them in a quote. */
function checkItem(
  raw: string,
  text: Token,
  whole: boolean,
  below: Rests[number] | undefined,
): void {
  const [rest, visible] = below ?? ['', false];
  for (const quoted of [false, true]) {
    if (whole) assert.deepStrictEqual(inItem(raw, quoted), [text], JSON.stringify(raw));
    if (visible && rest)
      assert.deepStrictEqual(
        inItem(`${raw}\n\n${rest}`, quoted),
        [text, space, ...inItem(rest, quoted)],
        JSON.stringify([raw, rest]),
      );
    inputs.items++;
  }
}

/** After a gap Marked goes on as in a new input. */
function checkGaps(source: string, first: Token, rests: Rests) {
  for (const [rest, visible] of rests) {
    if (!visible) continue;
    check(`${source}\n\n${rest}`, [first, space, ...marked.lexer(rest)]);
    inputs.gaps++;
  }
}

for (const line of vectors.trim().split('\n')) {
  const row = JSON.parse(line) as Law;
  if (row.law === 'fence') {
    const open = tokenAt(marked.lexer(row.header), 0, 'code');
    for (const [inner, text] of row.inners) {
      const raw = row.header + inner + row.run;
      const code = { ...open, raw, text };
      check(raw, [code]);
      check(`${raw}\n`, [{ ...code, raw: `${raw}\n` }]);
      checkGaps(raw, code, row.rests);
      inputs.fence++;
    }
  } else if (row.law === 'prose') {
    // Some lines are only text if an LF follows, such as a single backtick.
    for (const [raw, [text, [whole, [gap, flush]]]] of row.lines) {
      const block = { type: 'paragraph', raw, text, tokens: Lexer.lexInline(text) };
      if (whole) check(raw, [block]);
      // Every rest after some lines, and one rest after every line.
      const { rests } = row;
      const some = inputs.prose % 16 ? [rests[inputs.prose % rests.length] ?? ['', false]] : rests;
      if (gap)
        checkGaps(
          raw,
          block,
          some.filter(([rest]) => rest),
        );
      inputs.prose++;
      if (flush)
        checkItem(
          raw,
          { ...block, type: 'text' },
          whole,
          gap ? rests[inputs.prose % rests.length] : undefined,
        );
    }
    // Outside prose, only a provisional pipe line can skip the block read.
    for (const [text, pipe] of row.other) {
      const [first, second] = marked.lexer(text);
      if (first?.type !== 'paragraph' || second) continue;
      const stream = createIncrementalLexer();
      const previous = stream.write(text);
      const before = stream.stats.lexCalls;
      const next = stream.write('x');
      if (pipe) {
        assert.equal(stream.stats.lexCalls, before, JSON.stringify(text));
        assert.deepStrictEqual(previous, marked.lexer(text));
        assert.deepStrictEqual(next, marked.lexer(`${text}x`));
        inputs.pipes++;
      } else {
        assert.ok(stream.stats.lexCalls > before, JSON.stringify(text));
      }
      inputs.other++;
    }
  } else if (row.law === 'lead') {
    for (const [gap, below] of row.texts) {
      checkLead(gap, below, (text) => marked.lexer(text));
      for (const quoted of [false, true]) checkLead(gap, below, (text) => itemTokens(text, quoted));
    }
  } else {
    const empty = tokenAt(marked.lexer(row.header), 0, 'table');
    const cells = new Map<string, (typeof empty.rows)[number]>();
    for (const [body, [lines, [pipes, gap]]] of row.bodies) {
      if (!pipes && (/\n\n|^[^\S\n]+$/m.test(body) || rule.exec(`x\n:-\n${body}`)?.[3] !== body))
        continue;
      const rows = lines.map((text) => {
        // The cells of a line depend on the header and on this line only.
        const known =
          cells.get(text) ??
          tokenAt(marked.lexer(`${row.header}|p|\n${text}\n|q|`), 0, 'table').rows[1];
        assert.ok(known, JSON.stringify([row.header, body, text]));
        cells.set(text, known);
        return known;
      });
      const raw = row.header + body;
      const table = { ...empty, raw, rows };
      check(raw, [table]);
      if (gap)
        checkGaps(
          raw,
          table,
          row.rests.filter(([rest]) => rest),
        );
      inputs.table++;
    }
  }
}

// Complete rows change nothing in the text after them, and it changes nothing in them.
const lines = [
  '|x|',
  'y',
  '**z**|w',
  ' q',
  '`|`',
  '|',
  '\\|r',
  '&amp;|',
  '[k]|',
  ' | ',
  '\u2028|',
  '-',
  '\t|a',
];
const ends = [
  ...[
    '',
    '\n',
    '\n\n',
    '\nx',
    '|',
    '|x',
    '|x|\n',
    'y\n',
    'y\n\nz',
    '# h',
    '> q\n|x|',
    '- a\n\n  b',
    '---\n',
  ],
  ...[
    '```\nx',
    '    code',
    '|x|\n\n|y|\n|-|\n',
    '\n    code',
    ' \n|x|',
    '|x|\n***\n',
    '1. a',
    '2. a',
  ],
  ...[
    '|a|\n|-|\n|x|',
    '===',
    'x\n===',
    '\u00a0',
    '\u2028x',
    '|\u2028|\nx',
    '**b\nc**',
    '\t\nx',
    '+ a\n+ b',
  ],
];
for (const header of ['|a|b|\n|-|-|\n', 'a\n:-:|\n', 'a | *b*\n--|:--\n', '  |a|\n|-|\n']) {
  for (const one of lines)
    for (const two of ['', ...lines])
      for (const three of two ? ['', ...lines] : ['']) {
        const done = [one, two, three].filter(Boolean).join('\n') + '\n';
        const [before, more] = marked.lexer(header + done);
        if (before?.type !== 'table' || more || before.raw !== header + done) continue;
        const all = before as Tokens.Table;
        for (const tail of ends) {
          const [first, ...rest] = marked.lexer(header + tail);
          if (first?.type !== 'table') continue;
          const table = first as Tokens.Table;
          const raw = table.raw.startsWith(header)
            ? header + done + table.raw.slice(header.length)
            : (header + done).slice(0, -1);
          check(header + done + tail, [
            { ...all, raw, rows: [...all.rows, ...table.rows] },
            ...rest,
          ]);
          inputs.splits++;
        }
      }
}
assert.deepStrictEqual(inputs, {
  fence: 936,
  prose: 200749,
  items: 340230,
  lead: 64935,
  table: 15057,
  gaps: 251350,
  other: 95552,
  pipes: 307,
  splits: 175560,
});
console.log(
  'Marked follows the laws of fences, paragraphs and tables on 216742 inputs, 340230 texts in items, 64935 texts below blank lines, 251350 gaps and 175560 splits of rows.',
);
