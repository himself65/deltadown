import assert from 'node:assert/strict';
import {
  createIncrementalLexer,
  createMarkdownExtension,
  isTag,
  type MarkdownOptions,
} from 'deltadown';
import { Marked, marked, type TokensList } from 'marked';
import { test } from 'vitest';
import { tokenAt } from './tokens.ts';

const settings: MarkdownOptions = {
  tags: { stock: {}, reference: { attributes: ['url', 'href'] } },
};

function check(chunks: string[]) {
  const reader = new Marked(createMarkdownExtension(settings));
  const stream = createIncrementalLexer(settings);
  const rendered = createIncrementalLexer(settings);
  const parser = new Marked(rendered.extension);
  const history: [TokensList, TokensList][] = [];
  let source = '';
  for (const chunk of chunks) {
    source += chunk;
    const expected = reader.lexer(source);
    const tokens = stream.write(chunk);
    assert.deepStrictEqual(tokens, expected, source);
    assert.equal(parser.parse(source), reader.parse(source), source);
    assert.deepStrictEqual(rendered.end(), expected, source);
    history.push([tokens, expected]);
  }
  stream.reset();
  for (const [tokens, expected] of history) assert.deepStrictEqual(tokens, expected);
}

test('tags carry only declared attributes and their literal payload', () => {
  const stream = createIncrementalLexer(settings);
  const raw = '<reference extra="ignored" href="/safe" url=abc>**A** [X](url) & <i>';
  const open = tokenAt(stream.write(`See ${raw}`), 0, 'paragraph').tokens[1];
  assert.ok(open && isTag(open));
  assert.deepStrictEqual(open, {
    type: 'tag',
    name: 'reference',
    attributes: { href: '/safe', url: 'abc' },
    done: false,
    raw,
    text: '**A** [X](url) & <i>',
  });
  const done = tokenAt(stream.write('</reference>!'), 0, 'paragraph').tokens[1];
  assert.deepStrictEqual(done, { ...open, raw: `${raw}</reference>`, done: true });
  assert.equal(open.done, false);
  const parser = new Marked(createIncrementalLexer(settings).extension);
  assert.equal(parser.parseInline(`${raw}</reference>`), '**A** [X](url) &amp; &lt;i&gt;');
});

test('tag grammar is isolated and its allowlist is copied at construction', () => {
  const attrs = ['url'];
  const stream = createIncrementalLexer({ tags: { reference: { attributes: attrs } } });
  attrs.push('extra');
  const content = 'See <reference url="a" extra="b">sample</reference> and <stock>A</stock>';
  const tagged = stream.write(content);
  const spans = tokenAt(tagged, 0, 'paragraph').tokens;
  assert.deepStrictEqual(
    spans.filter(isTag).map((t) => t.attributes),
    [{ url: 'a' }],
  );
  for (const plain of [createIncrementalLexer(), createIncrementalLexer({})]) {
    assert.deepStrictEqual(plain.write(content), marked.lexer(content));
  }
  stream.reset();
  assert.deepStrictEqual(stream.write(content), tagged);
  assert.throws(
    () => createIncrementalLexer({ tags: { stock: { attributes: ['a*'] } } }),
    TypeError,
  );
  assert.throws(
    () => createIncrementalLexer(JSON.parse('{"tags":{"unknown":[]}}') as MarkdownOptions),
    TypeError,
  );
  assert.throws(
    () => createIncrementalLexer(JSON.parse('{"tags":{"stock":[]}}') as MarkdownOptions),
    TypeError,
  );
});

test('code spans and blocks precede tag recognition', () => {
  for (const source of [
    'See `<stock>X</stock>` and ``<reference url="/test">`</reference>``',
    '```html\n<stock>X</stock>\n```\n',
    '    <stock>X</stock>\n    <reference>Y</reference>',
  ]) {
    const stream = createIncrementalLexer(settings);
    for (let i = 0; i < source.length; i++) stream.write(source.charAt(i));
    assert.deepStrictEqual(stream.end(), marked.lexer(source));
  }
});

test('every tag boundary agrees with a one-shot grammar and retains old snapshots', () => {
  for (const source of [
    'Look at <stock>EXM</stock> and <stock>**literal**</stock>.',
    'A <reference href="/doc" skip="test">*not emphasis* [x](u)</reference> end.',
    'A <reference url="a>b">raw & <b> and `x`</reference>.',
    'A `<stock>X</stock>` <stock>Y</stock>.',
    'See **<stock>Z</stock>** and [x].\n\n[x]: /target',
    'Before\r\n\r\n# Title\n\n- See <stock>A</stock>\n- <reference>💡</reference>',
    '> A <stock>XYZ</stock>\n> B **ok**',
  ]) {
    check(source.split(''));
    for (let at = 1; at < source.length; at++) check([source.slice(0, at), source.slice(at)]);
  }
});

test('stable blocks are reused on writes that contain tags', () => {
  const stream = createIncrementalLexer(settings);
  const source = 'See <stock>ABC</stock>.\n\nNext <reference url="/example">text';
  const first = stream.update(source);
  const full = stream.stats.full;
  const second = stream.update(`${source}</reference>`);
  assert.strictEqual(first[0], second[0]);
  assert.equal(stream.stats.full, full);
  assert.deepStrictEqual(stream.update('replacement'), marked.lexer('replacement'));
});

test('inline HTML code still admits configured tags', () => {
  const stream = createIncrementalLexer(settings);
  const body = tokenAt(stream.write('Read <code><stock>X</stock></code> now'), 0, 'paragraph');
  assert.deepStrictEqual(
    body.tokens.filter(isTag).map((t) => t.text),
    ['X'],
  );
  check('Read <code><stock>X</stock></code> now'.split(''));
});
