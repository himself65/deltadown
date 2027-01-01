import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { Lexer, marked, type Token, type Tokens } from 'marked';
import { promote } from './promote.ts';

type Fields = [
  raw: string,
  text: string,
  childRaw: string,
  childText: string,
  checkbox: string,
  checked: boolean,
  literal: string,
];
type Law =
  | { law: 'title'; rows: [line: string, text: string][] }
  | { law: 'quote' | 'pipe' | 'parent' | 'incomplete'; rows: string[] }
  | { law: 'tasks'; rows: [source: string, loose: boolean, fields: Fields[]][] };

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'BlockVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
  },
);

const inputs = { title: 0, quote: 0, pipe: 0, tasks: 0, gaps: 0, rows: 0, resumed: 0, promoted: 0 };
const space: Token = { type: 'space', raw: '\n\n' };

function check(source: string, expected: Token[]) {
  const actual = marked.lexer(source);
  assert.deepStrictEqual([...actual], expected, JSON.stringify(source));
  assert.equal(Object.keys(actual.links).length, 0);
}

const letters = ['x', 'é *y*\n', 'a\n- b\n\nc', 'b | c\n-|-\n'];
const others = [
  '# h\n',
  '- a\n\n- b',
  '```\ny',
  '> q\nz',
  '|a|\n|-|',
  '[a]',
  '1. b\n\nc',
  '<div>',
  '===',
];

/** The block alone, with an LF, with a blank line and with every text after that. */
function block(source: string, token: (raw: string) => Token, rests: string[], all: boolean) {
  check(source, [token(source)]);
  check(`${source}\n`, [token(`${source}\n`)]);
  check(`${source}\n\n`, [token(source), space]);
  const some = all ? rests : [rests[inputs.gaps % rests.length] ?? 'x'];
  for (const rest of some) {
    check(`${source}\n\n${rest}`, [token(source), space, ...marked.lexer(rest)]);
    inputs.gaps++;
  }
}

function task([raw, text, childRaw, childText, box, checked, literal]: Fields, loose: boolean) {
  const checkbox = { type: 'checkbox', raw: box, checked };
  const inner = { type: 'text', raw: literal, text: literal, escaped: false };
  const tokens = loose
    ? [{ type: 'paragraph', raw: childRaw, text: childText, tokens: [checkbox, inner] }]
    : [checkbox, { type: 'text', raw: childRaw, text: childText, tokens: [inner] }];
  return { type: 'list_item', raw, task: true, loose, text, tokens, checked };
}

const parents: string[] = [];
const ends: string[] = [];
for (const line of vectors.trim().split('\n')) {
  const law = JSON.parse(line) as Law;
  if (law.law === 'title') {
    for (const [source, text] of law.rows) {
      const depth = source.indexOf(' ');
      const tokens = Lexer.lexInline(text);
      const token = (raw: string) => ({ type: 'heading', raw, depth, text, tokens });
      block(source, token, [...letters, ...others], inputs.title % 32 === 0);
      inputs.title++;
    }
  } else if (law.law === 'quote') {
    for (const text of law.rows) {
      const tokens = [{ type: 'paragraph', raw: text, text, tokens: Lexer.lexInline(text) }];
      const token = (raw: string) => ({ type: 'blockquote', raw, tokens, text });
      block(`> ${text}`, token, [...letters, ...others], inputs.quote % 32 === 0);
      inputs.quote++;
    }
  } else if (law.law === 'pipe') {
    for (const raw of law.rows) {
      const tokens = [{ type: 'text', raw, text: raw, escaped: false }];
      check(raw, [{ type: 'paragraph', raw, text: raw, tokens }]);
      inputs.pipe++;
    }
  } else if (law.law === 'tasks') {
    for (const [source, loose, fields] of law.rows) {
      const items = fields.map((row) => task(row, loose));
      const token = (raw: string) =>
        ({ type: 'list', raw, ordered: false, start: '', loose, items }) as Tokens.List;
      block(source, token, letters, inputs.tasks % 8 === 0);
      inputs.tasks++;
    }
  } else (law.law === 'parent' ? parents : ends).push(...law.rows);
}

// Complete tasks stay if the list after them has only tasks. One of the two parts can make the
// other one loose.
let state = 20_261_228;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
const known = new Set(parents);
const open = new Set(ends);
const pick = (rows: string[]) => rows[random(rows.length)] ?? '';
const isList = (token: Token | undefined): token is Tokens.List => token?.type === 'list';
for (let i = 0; i < 600_000; i++) {
  const gap = random(3) ? '\n' : '\n\n';
  const rows = Array.from({ length: 2 + random(3) }, () => pick(parents).trimEnd());
  const more = rows.join(gap) + (random(2) ? gap + pick(random(2) ? ends : parents) : '');
  const old = more.slice(0, more.length - random(12));
  const [list, other] = marked.lexer(old);
  if (!isList(list) || list.ordered || (other && other.type !== 'space')) continue;
  let offset = 0;
  for (const [n, item] of list.items.entries()) {
    if (n) {
      if (!known.has(list.items[n - 1]?.raw ?? '')) break;
      const [fresh, ...rest] = marked.lexer(more.slice(offset));
      if (!isList(fresh) || fresh.ordered || rest.length) continue;
      if (
        !fresh.items.every(
          ({ raw }, at) => known.has(raw) || (at === fresh.items.length - 1 && open.has(raw)),
        )
      )
        continue;
      const kept = list.items.slice(0, n);
      const loose = fresh.loose || kept.some(({ raw: text }) => text.endsWith('\n\n'));
      // A row that is no longer there made the old list loose.
      if (list.loose && !loose) continue;
      const items = [...kept, ...fresh.items].map((item) =>
        loose && !item.loose ? promote(item) : item,
      );
      check(more, [{ ...fresh, raw: more.slice(0, offset) + fresh.raw, loose, items }]);
      inputs.resumed++;
      if (fresh.loose !== list.loose) inputs.promoted++;
    }
    offset += item.raw.length;
  }
}
inputs.rows = known.size + open.size;
assert.deepStrictEqual(inputs, {
  title: 95860,
  quote: 8738,
  pipe: 110069,
  tasks: 1764,
  gaps: 146265,
  rows: 15437,
  resumed: 25520,
  promoted: 1169,
});
console.log('Marked follows the laws of simple blocks and tasks on 388216 inputs.');
