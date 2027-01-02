// The renderer with its caches and the Lean model of it draw the same snapshots. Each object of
// JavaScript has a number in Lean, so both find the HTML of an object again. Lean also says whether
// the objects of a stream are as the theorem needs them.
//
// Usage: node test/render-model.ts [seed] [streams per alphabet]
import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked, type Token, type Tokens } from 'marked';
import { cases } from '../fixtures/cases.ts';
import type { RenderCache, RenderTail } from '../src/render.ts';
import { alphabets } from './alphabets.ts';
import { ask } from './lean.ts';
import { tables } from './unicode.ts';

/** Text in which a block stays open for some time. */
const words: Record<string, string[]> = {
  answer: [
    ...['# Title', '\n\n', '\n\n', '\n', 'Some words', ' and **bold**', ' `code` ', '- item'],
    ...['\n- item', '\n- [ ] task', '> quote', '\n> ', '```js\n', 'let x = 1;\n', '```'],
    ...['\n```\n', '[link](/url)', '<div>\n', '.', 'A', '&', '<'],
  ],
  code: ['```js\n', '```\n', '~~~\n', '- ```\n', '> ~~~\n', 'x', '&', '<', '"', '\n', '\n  ', '`'],
  rows: [
    ...['|a|b|\n|-|-|\n', '|a|b|\n|-|-|\n', '- |a|\n  |-|\n', '|c|d|\n', '|c|d|\n', '  |e|\n'],
    ...['|e', '|', '\n', '**f**', '\n\n', 'g', '&'],
  ],
  spans: ['a', ' ', '**b** ', '*c* ', '`d` ', '[e](u) ', '<b>', '&', '\n', '\n\n', '**', '`', '['],
  ...alphabets,
};

const [seed = 1, count = 150] = process.argv.slice(2).map(Number);
let state = seed;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}

/** What happens to a stream. Only `parse` draws. */
type Step = [kind: 'parse' | 'update' | 'reset', text: string];

function steps(pieces: string[]): Step[] {
  const all: Step[] = [];
  let source = '';
  for (const piece of pieces) {
    const change = random(24);
    if (change === 0) {
      all.push(['reset', '']);
      source = '';
    } else if (change === 1) source = source.slice(0, random(source.length + 1));
    else if (change === 2) source = source.slice(random(source.length + 1));
    for (const part of random(3) ? [piece] : piece.split('')) {
      source += part;
      all.push([random(5) ? 'parse' : 'update', source]);
    }
  }
  return all;
}
const pick = (pieces: string[], most: number) =>
  Array.from({ length: 1 + random(most) }, () => pieces[random(pieces.length)] ?? '');
const streams = Object.values(words).flatMap((pieces) =>
  Array.from({ length: count }, () => steps(pick(pieces, 14))),
);
// A table loses its last row if more text makes another block of this line. A row in it changes if
// its link gets a target.
const rows = ['|c|d|\n', '|[x]|\n', '|[x]|e|\n', 'f\n', '|**g**'];
const ends = ['#, h', '-, x', '``,`\n', '<di,v>\n', '\n,[x]: /u\n', '\n,y,\n\n[x]: /u\n'];
for (let i = 0; i < 4 * count; i++) {
  const end = ends[random(ends.length)]?.split(',') ?? [];
  streams.push(steps(['|a|b|\n|-|-|\n', ...pick(rows, 5), ...end, ...pick(rows, 2)]));
}
// Lean reads each text from its start, so there are only a few for each of the long documents.
for (const { chunks } of cases()) {
  const text = chunks.join('');
  streams.push(
    Array.from({ length: 6 }, (_, i) => ['parse', text.slice(0, (text.length * (i + 1)) / 6)]),
  );
}

// Lean has no half of a surrogate pair in its strings, so both sides write another character.
const encode = (text: string) =>
  text.replace(/[\ud800-\udfff]/g, (unit) => String.fromCodePoint(0x100000 + unit.charCodeAt(0)));

/** The number of an object, of its array of rows and of the objects in it. */
type Numbers = [id: number, rows: number, children: Numbers[]];
/** The open block. `other` is what stays the same of a fence, or how many tokens can stay. */
type Tail = [kind: 'fence' | 'spans', block: number, other: number] | null;
type Frame = [source: string, tail: Tail, numbers: Numbers[]];

/** All HTML in the cache, as `entries` in Lean writes it. */
function entries(ids: Map<object, number>, cache: RenderCache) {
  const all = <K extends object, V>(map: WeakMap<K, V>, fields: (value: V) => unknown[]) =>
    [...ids].flatMap(([object, id]) => {
      const value = map.get(object as K);
      return value === undefined ? [] : [[id, ...fields(value)]];
    });
  const part = ({ end, html }: { end: number; html: string }) => [end, encode(html)];
  return [
    all(cache.blocks, (html) => [encode(html)]),
    all(cache.tables, ({ head, rows, body, html }) => {
      const objects = [ids.get(rows), rows.map((row) => ids.get(row))];
      return [encode(head), ...objects, encode(body), encode(html)];
    }),
    all(cache.fences, part),
    all(cache.spans, part),
  ];
}

/** How often there was HTML in the cache. For a table with other rows than before, it depends. */
const found = { blocks: 0, more: 0, fewer: 0, changed: 0, fences: 0, spans: 0 };

function draw(all: Step[]) {
  const ids = new Map<object, number>();
  const frames: Frame[] = [];
  const html: string[] = [];
  let cache: RenderCache | undefined;

  function number(value: object): number {
    const id = ids.get(value) ?? ids.size;
    ids.set(value, id);
    return id;
  }
  function numbers(token: Token): Numbers {
    if (cache?.blocks.has(token)) found.blocks++;
    if (token.type !== 'table') {
      const inside = 'tokens' in token ? token.tokens : undefined;
      const children = token.type === 'list' ? (token as Tokens.List).items : inside;
      return [number(token), 0, children?.map(numbers) ?? []];
    }
    const { header, rows } = token as Tokens.Table;
    const last = cache?.tables.get(header);
    if (last && last.rows !== rows) {
      const same = last.rows.slice(0, -1).every((row, i) => row === rows[i]);
      found[last.rows.length > rows.length ? 'fewer' : same ? 'more' : 'changed']++;
    }
    const lines = [header, ...rows].map((cells): Numbers => {
      return [number(cells), 0, cells.map((c) => [number(c), 0, c.tokens.map(numbers)])];
    });
    return [number(token), number(rows), lines];
  }
  function tail(open: RenderTail | undefined): Tail {
    if (!open) return null;
    if (open.kind === 'fence') {
      if (cache?.fences.has(open.identity)) found.fences++;
      return ['fence', number(open.token), number(open.identity)];
    }
    const [first] = open.token.tokens;
    if (first && cache?.spans.has(first)) found.spans++;
    return ['spans', number(open.token), open.index];
  }

  const stream = createIncrementalLexer();
  const provide = stream.extension.hooks?.provideLexer;
  assert.ok(provide);
  // This is the extension of the stream, but it writes down what the renderer gets.
  const parser = new Marked({
    hooks: {
      provideLexer(block) {
        const lexer = provide.call(this, block);
        assert.ok(typeof lexer === 'function');
        return (source, options) => {
          const tokens = lexer(source, options);
          // Both are private, and both are there at run time.
          const renderer = options?.renderer as unknown as {
            cache: RenderCache;
            current: () => RenderTail | undefined;
          };
          cache = renderer.cache;
          const text = encode(source.replace(/\r\n|\r/g, '\n'));
          frames.push([text, tail(renderer.current()), tokens.map(numbers)]);
          return tokens;
        };
      },
    },
  });
  for (const [kind, text] of all) {
    if (kind === 'reset') stream.reset();
    else if (kind === 'update') stream.update(text);
    else {
      const actual = parser.parse(text, { async: false });
      assert.equal(actual, marked.parse(text, { async: false }));
      html.push(encode(actual));
    }
  }
  return { frames, count: ids.size, html, cache: cache ? entries(ids, cache) : [[], [], [], []] };
}

const drawn = streams.map(draw);
const answers = await ask('RenderVectors', [
  tables(streams.map((all) => all.map(([, text]) => text).join(''))),
  ...drawn.map(({ count, frames }) => [count, frames]),
]);
assert.equal(answers.length, streams.length);
let snapshots = 0;
for (const [i, { html, cache }] of drawn.entries()) {
  const name = JSON.stringify(streams[i]);
  assert.deepStrictEqual(JSON.parse(answers[i] ?? ''), [true, html, cache], name);
  snapshots += html.length;
}
// Each of these has to happen, or the comparison says nothing about it.
for (const [name, times] of Object.entries(found)) assert.ok(times >= count / 10, name);
const total = Object.values(found).reduce((a, b) => a + b);
console.log(
  `The Lean model of the renderer draws ${String(snapshots)} snapshots of ${String(streams.length)} ` +
    `streams like the renderer, which finds HTML in its caches ${String(total)} times.`,
);
