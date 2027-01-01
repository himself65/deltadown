import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { Lexer, marked, type Token, type Tokens } from 'marked';
import { promote } from './promote.ts';

/** The grammar inside a quote or an item. */
function inside(text: string, item: boolean) {
  const lexer = new Lexer();
  lexer.state.top = !item;
  lexer.state.inBlockquote = !item;
  return lexer.lex(text);
}

const isList = (token: Token | undefined): token is Tokens.List => token?.type === 'list';

const hasGap = (tokens: Token[]) =>
  tokens.some((token) => token.type === 'space' && /\n.*\n/.test(token.raw));

const inputs = {
  ...{ quote: 0, grow: 0, tabs: 0, next: 0 },
  ...{ split: 0, edits: 0, promoted: 0, tasks: 0, anchors: 0 },
};

function check(source: string, expected: unknown[]) {
  const actual = marked.lexer(source);
  assert.deepStrictEqual([...actual], expected, JSON.stringify(source));
  assert.equal(Object.keys(actual.links).length, 0);
}

let state = 20_261_228;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
/** Up to this many pieces. */
const join = (pieces: string[], most: number) =>
  Array.from({ length: 1 + random(most) }, () => pieces[random(pieces.length)]).join('');

// The last item of a list and more text for it. Lean says whether the law has something to say.
const marks = ['- ', '1. ', ' *  ', '+    ', '-     ', '123) ', '-\t', ' 7)\t', '  - '];
const growing: [raw: string, text: string, delta: string][] = [];
while (growing.length < 300_000) {
  const mark = marks[random(marks.length)] ?? '';
  const indent = ' '.repeat(mark.includes('\t') ? 4 : mark.length);
  const pieces = [
    ...['a', ' ', `\n${indent}`, `\n${indent}`, `\n${indent}`, '\n', '- b', '1. ', '```', '# h'],
    ...['> q', '*', '_', '-', '[x]', '[\u00a0]', '[k]', '|', '|-|', ':', '    ', '<div>', '\u00a0'],
  ];
  const old = mark + join([...pieces, '\t', '\n\t'], 5);
  const before = marked.lexer((random(3) ? '' : `${mark.trim()} z\n`) + old);
  const [list] = before;
  const item = isList(list) ? list.items.at(-1) : undefined;
  // The text of a task is not there without its box, and the law is not about tasks.
  if (!item || item.task || Object.keys(before.links).length) continue;
  growing.push([item.raw, item.text, join(pieces, 4)]);
}

type Law =
  | { law: 'quote'; rows: [raw: string, text: string][] }
  | { law: 'first' | 'second'; rows: string[] }
  | {
      law: 'grow';
      rows: (
        | [more: string, body: string, spaces: string, ending: string, number: number | null]
        | null
      )[];
    };

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ListVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    input: growing.map((row) => `${JSON.stringify(row)}\n`).join(''),
    maxBuffer: 64 * 1024 * 1024,
  },
);

/** Marked puts the tabs of the source back into the code of a fence. */
const withoutCode = ({ items, ...list }: Tokens.List) => ({
  ...list,
  items: items.map((item) => ({
    ...item,
    tokens: item.tokens.map((token) =>
      token.type === 'code' && token.codeBlockStyle !== 'indented' ? { ...token, text: '' } : token,
    ),
  })),
});

let firsts: string[] = [];
for (const line of vectors.trim().split('\n')) {
  const law = JSON.parse(line) as Law;
  if (law.law === 'quote') {
    for (const [raw, text] of law.rows) {
      const tokens = [...inside(text, false)];
      check(raw, [{ type: 'blockquote', raw, tokens, text }]);
      inputs.quote++;
    }
  } else if (law.law === 'grow') {
    for (const [i, row] of law.rows.entries()) {
      const [old, before, delta] = growing[i] ?? ['', '', ''];
      if (!row) continue;
      const [more, body, spaces, ending, number] = row;
      const text = before + more;
      const inner = inside(text, true);
      if (Object.keys(inner.links).length) continue;
      const raw = old + body;
      const loose = hasGap(inner);
      const tokens = [...inner];
      const item = { type: 'list_item', raw, task: false, loose: false, text, tokens } as const;
      const list: Tokens.List = {
        type: 'list',
        raw: raw + ending,
        ordered: number !== null,
        start: number ?? '',
        loose,
        items: [loose ? promote(item) : item],
      };
      const space = spaces.length > 1 ? [{ type: 'space', raw: spaces }] : [];
      if (raw.includes('\t')) {
        const [actual, ...rest] = marked.lexer(old + delta);
        const [alone] = marked.lexer(raw);
        assert.ok(isList(actual) && isList(alone), JSON.stringify([old, delta]));
        assert.deepStrictEqual(actual.items, alone.items);
        assert.deepStrictEqual([withoutCode(actual), ...rest], [withoutCode(list), ...space]);
        inputs.tabs++;
      } else check(old + delta, [list, ...space]);
      inputs.grow++;
    }
  } else if (law.law === 'first') firsts = law.rows;
  else {
    for (const [i, text] of firsts.entries()) {
      const tokens = Lexer.lexInline(text);
      assert.deepStrictEqual([...inside(text, true)], [{ type: 'text', raw: text, text, tokens }]);
      for (let j = i % 7; j < law.rows.length; j += 7) {
        const bullet = '-*+'.charAt((i + j) % 3);
        const second = `${bullet} ${law.rows[j] ?? ''}`;
        const [list, ...rest] = marked.lexer(second);
        if (!isList(list)) continue;
        const raw = `${bullet} ${text}\n`;
        const tokens = [...inside(text, true)];
        const item = { type: 'list_item', raw, task: false, loose: false, text, tokens } as const;
        check(raw + second, [
          { ...list, raw: raw + list.raw, items: [item, ...list.items] },
          ...rest,
        ]);
        inputs.next++;
      }
    }
  }
}

// Complete rows stay, and the text after them is a list like without them, if the mode of the
// list stays. This text can also replace the old one. An anchor above it could stay open. Older versions of Marked can move a box, so
// only one of the two parts has one with text behind it.
const hasBox = (text: string) => /\[[\t\fxX\p{Z}]\][ \t]+\S/u.test(text);
const pieces = [
  ...[
    '- a',
    '- ',
    '-',
    '* b',
    '+ c',
    '1. d',
    '2. e',
    '1) f',
    '10. ',
    '\n',
    '\n',
    '\n',
    '\n\n',
    '  ',
    '   ',
  ],
  ...[
    ' ',
    'x',
    '*',
    '_',
    '**s**',
    '`',
    '```',
    '[k]',
    '# h',
    '> q',
    '---',
    '***',
    '|',
    '\n  |-|',
    '    ',
    '\t',
  ],
  ...[
    '\n- g',
    '\n- h',
    '\n2. i',
    '\n3. j',
    '\n  - k',
    '\n\n- l',
    '\n  m',
    '\n   n',
    '<b>',
    '<div>',
    '\u00a0',
    ']:',
    ...['- [x] ', '\n- [ ] t', '[x]', '<a>', '<a href="x">', '</a>', 'http://x.y '],
  ],
];
/** Another item of the same list as the one at the start of this text. */
function twin(text: string): string {
  const [, indent = '', marker = ''] = /^( *)(\d*.)/.exec(text) ?? [];
  const number = marker.length > 1 ? String(1 + random(12)) : '';
  return `${indent}${number}${marker.slice(-1)} ${join(pieces, 4)}`;
}
for (let i = 0; i < 400_000; i++) {
  const old = (random(2) ? '- a\n' : '1. a\n') + join(pieces, 6);
  const before = marked.lexer(old);
  const [list] = before;
  if (!isList(list) || Object.keys(before.links).length) continue;
  const longer = old + (random(3) ? join(pieces, 4) : '');
  let offset = 0;
  for (const [n, item] of list.items.entries()) {
    const above = old.slice(0, offset);
    for (const more of n ? [longer.slice(offset), twin(old.slice(offset))] : []) {
      const [fresh, ...rest] = marked.lexer(more);
      if (!isList(fresh) || fresh.ordered !== list.ordered) continue;
      const kept = list.items.slice(0, n);
      const same = list.loose === fresh.loose;
      const seen = kept.some(({ raw, tokens }) => /\n[ \t]*\n$/.test(raw) || hasGap(tokens));
      if (list.loose !== (seen || fresh.loose) || /<a/i.test(above)) continue;
      if (hasBox(above) && hasBox(more)) continue;
      const items = [...kept, ...(same ? fresh.items : fresh.items.map(promote))];
      check(above + more, [{ ...list, raw: above + fresh.raw, items }, ...rest]);
      inputs.split++;
      if (!(above + more).startsWith(old)) inputs.edits++;
      if (!same) inputs.promoted++;
      if (hasBox(above + more)) inputs.tasks++;
      if (/<a/i.test(more)) inputs.anchors++;
    }
    offset += item.raw.length;
  }
}
assert.deepStrictEqual(inputs, {
  quote: 75_109,
  grow: 239_782,
  tabs: 74_334,
  next: 310_443,
  split: 165_399,
  edits: 80_185,
  promoted: 80_645,
  tasks: 28_044,
  anchors: 19_455,
});
console.log('Marked follows the laws of quotes and lists on 790733 inputs.');
