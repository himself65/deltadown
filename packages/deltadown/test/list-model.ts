import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { Lexer, marked, type Token, type Tokens } from 'marked';

type Law =
  | { law: 'quote'; mark: string; rows: [raw: string, text: string][] }
  | {
      law: 'body';
      mark: string;
      rows: [src: string, body: string, text: string, spaces: string, ending: string][];
    }
  | { law: 'first' | 'second'; mark: string; rows: string[] };

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'ListVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
  },
);

/** The grammar inside a quote or an item. */
function inside(text: string, item: boolean) {
  const lexer = new Lexer();
  lexer.state.top = !item;
  lexer.state.inBlockquote = !item;
  return lexer.lex(text);
}

const isList = (token: Token | undefined): token is Tokens.List => token?.type === 'list';

/** In a loose list the texts of an item are paragraphs. */
function promote(item: Tokens.ListItem): Tokens.ListItem {
  const tokens = item.tokens.map((token) =>
    token.type === 'text' ? { ...token, type: 'paragraph' } : token,
  );
  return { ...item, loose: true, tokens };
}

const inputs = { quote: 0, body: 0, next: 0, split: 0, promoted: 0 };
let firsts: string[] = [];

function check(source: string, expected: Token[]) {
  const actual = marked.lexer(source);
  assert.deepStrictEqual([...actual], expected, JSON.stringify(source));
  assert.equal(Object.keys(actual.links).length, 0);
}

for (const line of vectors.trim().split('\n')) {
  const law = JSON.parse(line) as Law;
  if (law.law === 'quote') {
    for (const [raw, text] of law.rows) {
      const tokens = [...inside(text, false)];
      check(raw, [{ type: 'blockquote', raw, tokens, text }]);
      inputs.quote++;
    }
  } else if (law.law === 'body') {
    const ordered = /\d/.test(law.mark);
    for (const [src, body, text, spaces, ending] of law.rows) {
      const tokens = [...inside(text, true)];
      const loose = tokens.some((token) => token.type === 'space' && /\n.*\n/.test(token.raw));
      const raw = law.mark + body;
      const item = { type: 'list_item', raw, task: false, loose: false, text, tokens } as const;
      const list = {
        type: 'list',
        raw: raw + ending,
        ordered,
        start: ordered ? Number.parseInt(law.mark, 10) : '',
        loose,
        items: [loose ? promote(item) : item],
      };
      check(law.mark + src, spaces.length > 1 ? [list, { type: 'space', raw: spaces }] : [list]);
      inputs.body++;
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

// Complete rows stay, and the text after them is a list like without them.
let state = 20_261_228;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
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
const text = (most: number) =>
  Array.from({ length: 1 + random(most) }, () => pieces[random(pieces.length)]).join('');
for (let i = 0; i < 600_000; i++) {
  const old = (random(2) ? '- a\n' : '1. a\n') + text(6);
  const more = old + (random(3) ? text(4) : '');
  if (/\[[ xX]\]|<a/i.test(more)) continue;
  const before = marked.lexer(old);
  const [list] = before;
  if (!isList(list) || Object.keys(before.links).length) continue;
  let offset = 0;
  for (const [n, item] of list.items.entries()) {
    if (n) {
      const [fresh, ...rest] = marked.lexer(more.slice(offset));
      if (isList(fresh) && fresh.ordered === list.ordered) {
        const kept = list.items.slice(0, n);
        const same = list.loose === fresh.loose;
        const seen = list.loose && kept.some(({ raw }) => raw.endsWith('\n\n'));
        if (same || seen) {
          const items = [...kept, ...(same ? fresh.items : fresh.items.map(promote))];
          const raw = more.slice(0, offset) + fresh.raw;
          check(more, [{ ...list, raw, items }, ...rest]);
          inputs.split++;
          if (!same) inputs.promoted++;
        }
      }
    }
    offset += item.raw.length;
  }
}
assert.deepStrictEqual(inputs, {
  quote: 75109,
  body: 386013,
  next: 292266,
  split: 65311,
  promoted: 29689,
});
console.log('Marked follows the laws of quotes and lists on 818699 inputs.');
