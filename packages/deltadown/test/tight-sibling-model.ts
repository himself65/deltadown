import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension, type MarkdownOptions } from 'deltadown';
import { Marked, type Token, type Tokens, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  chunk: string;
  raw: string;
  spacer: string;
  items: { raw: string; text: string; spans: { type: string; raw: string }[] }[];
}

interface Fixture {
  prior: string[];
  independent: boolean;
  steps: (Step | { chunk: string })[];
}

interface Ending {
  source: string;
  ending: Step;
  rest: string;
  ordered: boolean;
}

interface Edit {
  prior: string[];
  first: Step;
  last: Step;
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TightSiblingVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n')
  .map((row) => JSON.parse(row) as Fixture | Edit | Ending);
const endings = vectors.filter((row) => 'ending' in row);
const edits = vectors.filter((row) => 'first' in row);
const appends = vectors.filter((row) => 'steps' in row);

function compare(step: Step, tokens: Token[], ordered = false) {
  const list = tokenAt(tokens, 0, 'list');
  assert.equal(list.loose, false);
  assert.equal(list.ordered, ordered);
  assert.equal(list.raw, step.raw);
  assert.equal(tokens[1]?.raw ?? '', step.spacer);
  assert.equal(list.items.length, step.items.length);
  for (const [index, item] of list.items.entries()) {
    const expected = step.items[index];
    assert.ok(expected);
    assert.equal(item.raw, expected.raw);
    assert.equal(item.text, expected.text);
    assert.equal(item.task, false);
    assert.equal(item.tokens.length, 1);
    const block = tokenAt(item.tokens, 0, 'text');
    assert.equal(block.raw, expected.text);
    assert.equal(block.text, expected.text);
    assert.deepStrictEqual(
      block.tokens?.map(({ type, raw }) => ({ type, raw })),
      expected.spans,
    );
  }
  return list;
}

function strong(item: Tokens.ListItem) {
  const block = tokenAt(item.tokens, 0, 'text');
  assert.ok(block.tokens);
  return tokenAt(block.tokens, 0, 'strong');
}

// A guarded edit needs an existing block cut and raw LF offsets.
function checkEdit(
  { prior, first, last }: Edit,
  options: MarkdownOptions | undefined,
  reader: Marked,
) {
  const stream = createIncrementalLexer(options);
  const renderer = new Marked(createIncrementalLexer(options).extension);
  const history: [TokensList, TokensList][] = [];
  function check(source: string) {
    const actual = stream.update(source);
    const expected = reader.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    assert.equal(renderer.parse(source), reader.parse(source), source);
    history.push([actual, expected]);
    return actual;
  }
  const fixed = prior.join('');
  const initial = check(fixed + first.chunk);
  const previous = compare(first, initial.slice(prior.length));
  const source = fixed + first.chunk.slice(0, first.chunk.lastIndexOf('\n') + 1) + last.chunk;
  const before = stream.stats;
  const changed = check(source);
  const list = compare(last, changed.slice(prior.length));
  assert.equal(stream.stats.lexCalls - before.lexCalls, 1, source);
  assert.equal(stream.stats.lexUnits - before.lexUnits, last.chunk.length, source);
  for (const [i, token] of initial.slice(0, prior.length).entries())
    assert.strictEqual(changed[i], token, source);
  for (const [i, item] of previous.items.slice(0, -1).entries())
    assert.strictEqual(list.items[i], item, source);
  assert.notStrictEqual(list.items.at(-1), previous.items.at(-1));
  check(source + ' more [id]');
  check(source + ' more [id]\n\n[id]: /late');
  stream.reset();
  for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
  return history.length;
}

function checkEnding(
  { source, ending, rest, ordered }: Ending,
  options: MarkdownOptions | undefined,
  reader: Marked,
  newline: string,
) {
  const stream = createIncrementalLexer(options);
  const renderer = new Marked(createIncrementalLexer(options).extension);
  const start = source.replaceAll('\n', newline);
  const delta = ending.chunk.replaceAll('\n', newline);
  const previous = stream.write(start);
  const expected = reader.lexer(start);
  assert.deepStrictEqual(previous, expected);
  assert.equal(renderer.parse(start), reader.parse(start));
  const cost = stream.stats;
  const actual = stream.write(delta);
  assert.deepStrictEqual(actual, reader.lexer(start + delta));
  assert.equal(renderer.parse(start + delta), reader.parse(start + delta));
  assert.equal(stream.stats.lexCalls, cost.lexCalls);
  const before = tokenAt(previous, 0, 'list');
  const list = compare(ending, actual.slice(0, 1), ordered);
  assert.equal(
    actual
      .slice(1)
      .map((token) => token.raw)
      .join(''),
    rest,
  );
  if (rest) assert.strictEqual(list, before);
  else {
    const last = list.items.at(-1);
    const prior = before.items.at(-1);
    assert.ok(last && prior);
    assert.strictEqual(strong(last), strong(prior));
  }
  stream.reset();
  assert.deepStrictEqual(previous, expected);
}

let finished = 0;
let joins = 0;
let prefixed = 0;
let blocked = 0;
let reused = 0;
let rejected = 0;
let prefixes = 0;
let editPrefixes = 0;
for (const options of [
  undefined,
  {
    cjkEmphasis: true,
    singleTilde: false,
    cjkUrlBoundary: true,
    tags: { stock: {}, reference: {} },
  },
]) {
  const reader = options ? new Marked(createMarkdownExtension(options)) : new Marked();
  for (const edit of edits) editPrefixes += checkEdit(edit, options, reader);
  for (const newline of ['\n', '\r\n']) {
    for (const ending of endings) {
      checkEnding(ending, options, reader, newline);
      finished++;
    }
    for (const { prior: blocks, steps, independent } of appends) {
      let kept: Token[] | undefined;
      const stream = createIncrementalLexer(options);
      const renderer = new Marked(createIncrementalLexer(options).extension);
      const history: [TokensList, TokensList][] = [];
      let source = '';
      let previous: Tokens.List | undefined;
      for (const step of steps) {
        const input = previous ? step.chunk : blocks.join('') + step.chunk;
        const delta = input.replaceAll('\n', newline);
        source += delta;
        const before = stream.stats;
        const actual = stream.write(delta);
        const expected = reader.lexer(source);
        assert.deepStrictEqual(actual, expected, source);
        assert.equal(renderer.parse(source), reader.parse(source), source);
        history.push([actual, expected]);
        prefixes++;
        if (!('items' in step)) {
          // A pending space would become part of the earlier item's text.
          assert.equal(stream.stats.full - before.full, 1, source);
          rejected++;
          continue;
        }
        kept ??= actual.slice(0, blocks.length);
        assert.deepStrictEqual(
          kept.map((block) => block.raw),
          blocks,
        );
        const list = compare(step, actual.slice(blocks.length));
        if (previous) {
          const lf = step.chunk.indexOf('\n');
          const units = stream.stats.lexUnits - before.lexUnits;
          const line = step.chunk.length - lf - 1;
          if (!independent) {
            assert.ok(units > line, source);
            blocked++;
            previous = list;
            continue;
          }
          for (const [i, token] of kept.entries()) assert.strictEqual(actual[i], token, source);
          if (blocks.length) prefixed++;
          assert.equal(stream.stats.lexCalls - before.lexCalls, 1, source);
          assert.equal(units, line, source);
          for (const [index, prior] of previous.items.slice(0, -1).entries()) {
            assert.strictEqual(list.items[index], prior, source);
          }
          const prior = previous.items.at(-1);
          const closed = list.items.at(-2);
          assert.ok(prior && closed);
          assert.notStrictEqual(closed, prior);
          assert.strictEqual(strong(closed), strong(prior), source);
          if (!lf) {
            assert.strictEqual(closed.tokens, prior.tokens, source);
            reused++;
          }
          joins++;
        }
        previous = list;
      }
      stream.reset();
      for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
    }
  }
}
assert.deepStrictEqual(
  [appends.length, prefixes, joins, reused, rejected, prefixed, blocked],
  [96, 1464, 936, 288, 36, 72, 108],
);
assert.equal(finished, 72);
assert.deepStrictEqual([edits.length, editPrefixes], [54, 432]);
console.log(
  `Lean / JS / Marked agree on ${String(finished)} list endings, ${String(editPrefixes)} last-item edit prefixes and ${String(prefixes)} tight list prefixes, with ${String(joins)} new siblings, including ${String(prefixed)} after settled links, ${String(blocked)} label rejections and ${String(rejected)} space rejections.`,
);
