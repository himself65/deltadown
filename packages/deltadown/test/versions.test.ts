// A version of Marked that the fast paths do not know. Vitest gives every file its own modules,
// so the altered rule stays here.
import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';
import { afterEach, beforeAll, beforeEach, expect, test, vi } from 'vitest';

beforeAll(() => {
  // The rule for headings of a grammar in which a heading needs no space.
  const rules = Lexer.rules;
  for (const block of Object.values(rules.block))
    Object.assign(block, { heading: /^ {0,3}(#{1,6})(?=[^#\n])([^\n]*)(?:\n+|$)/ });
});

beforeEach(() => {
  vi.spyOn(console, 'warn').mockImplementation(() => undefined);
});
afterEach(() => {
  vi.unstubAllEnvs();
  vi.restoreAllMocks();
});

// These two come first: the message appears once for all streams.
test('an unknown version gives no message in production', () => {
  vi.stubEnv('NODE_ENV', 'production');
  assert.equal(createIncrementalLexer().incremental, false);
  expect(console.warn).not.toHaveBeenCalled();
});

test('an unknown version gives one message in development', () => {
  vi.stubEnv('NODE_ENV', 'development');
  for (const options of [undefined, { math: true, footnotes: true }])
    createIncrementalLexer(options).write('a[^1]\n\n[^1]: b');
  expect(console.warn).toHaveBeenCalledOnce();
  expect(console.warn).toHaveBeenCalledWith(
    expect.stringMatching(
      /not known \([a-z0-9]+\).*Install marked 18\.4\.3, 18\.4\.4 or 18\.4\.5\./,
    ),
  );
});

const text =
  '#Title\n\nSome **bold**\ntext\n\n- a\n- [x] b\n\n|a|\n|-|\n|c|\n\n```\nd\n\n\n[r]: /u\n';

test('an unknown version gets the complete text with every write', () => {
  const stream = createIncrementalLexer();
  const parser = new Marked(createIncrementalLexer().extension);
  assert.equal(stream.incremental, false);
  let previous: TokensList = stream.end();
  let json = JSON.stringify(previous);
  for (let end = 1; end <= text.length; end++) {
    const source = text.slice(0, end);
    const tokens = stream.write(text.slice(end - 1, end));
    assert.deepStrictEqual(tokens, marked.lexer(source));
    assert.equal(parser.parse(source), marked.parse(source));
    assert.equal(JSON.stringify(previous), json);
    if (end > 10) assert.strictEqual(tokens[0], previous[0]);
    previous = tokens;
    json = JSON.stringify(tokens);
  }
  assert.equal(stream.end()[0]?.type, 'heading');
  assert.equal(stream.stats.full, text.length);
});

test('options work with an unknown version', () => {
  const options = { math: true, footnotes: true, tags: { ref: { attributes: ['id'] } } };
  const oracle = new Marked(createMarkdownExtension(options));
  const stream = createIncrementalLexer(options);
  const parser = new Marked(createIncrementalLexer(options).extension);
  assert.equal(stream.incremental, false);
  const source = `${text}\`\`\`\n\n$$a$$ and <ref id="1">x</ref>[^1]\n\n[^1]: Note *one*\n`;
  for (let end = 3; end < source.length + 3; end += 3) {
    const prefix = source.slice(0, end);
    // A hook does not reach marked.lexer(), so a new stream is the reference for formulas.
    const expected = createIncrementalLexer(options).write(prefix);
    assert.deepStrictEqual(stream.write(source.slice(end - 3, end)), expected);
    assert.equal(parser.parse(prefix), oracle.parse(prefix));
  }
});

test('an unknown version can replace, reset and go on after an error', () => {
  const stream = createIncrementalLexer();
  stream.write('one\n\ntwo');
  assert.deepStrictEqual(stream.update('one\n\n2'), marked.lexer('one\n\n2'));
  const before = stream.end();
  const { inlineTokens } = Lexer.prototype;
  Lexer.prototype.inlineTokens = () => {
    throw new RangeError('stack');
  };
  try {
    assert.throws(() => stream.write(' [a](b'), RangeError);
  } finally {
    Lexer.prototype.inlineTokens = inlineTokens;
  }
  assert.strictEqual(stream.end(), before);
  assert.deepStrictEqual(stream.write(')'), marked.lexer('one\n\n2 [a](b)'));
  stream.reset();
  assert.equal(stream.end().length, 0);
  assert.equal(stream.stats.writes, 0);
  // @ts-expect-error -- Plain JavaScript can pass anything.
  assert.throws(() => stream.write(1), TypeError);
});
