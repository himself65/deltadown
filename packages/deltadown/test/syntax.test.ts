import assert from 'node:assert/strict';
import {
  createIncrementalLexer,
  createMarkdownExtension,
  isFootnote,
  isFootnoteReference,
  isMath,
  type MarkdownOptions,
} from 'deltadown';
import { Marked, marked, type Token, type Tokens } from 'marked';
import { test } from 'vitest';
import { checkSyntax } from './syntax-model.ts';

const all = { math: { singleDollar: true }, footnotes: true };

/** A short form of the tokens, to read them in the tables below. */
const show = (tokens: Token[]): string =>
  tokens
    .filter((token) => token.type !== 'space')
    .map((token): string => {
      if (isMath(token))
        return `${token.display ? 'M' : 'm'}${token.done ? '' : '…'}<${token.text}>`;
      if (isFootnoteReference(token)) return `^${String(token.number)}`;
      if (isFootnote(token)) return `note ${String(token.number)}(${show(token.tokens)})`;
      if (token.type === 'list')
        return `list(${(token as Tokens.List).items.map((item) => show(item.tokens)).join(' | ')})`;
      if (token.type === 'table')
        return `table(${[(token as Tokens.Table).header, ...(token as Tokens.Table).rows].map((row) => row.map((cell) => show(cell.tokens)).join(' | ')).join(' / ')})`;
      return 'tokens' in token && token.tokens
        ? `${token.type}(${show(token.tokens)})`
        : JSON.stringify('text' in token ? token.text : token.raw);
    })
    .join(' ');

const read = (source: string, options: MarkdownOptions = all) =>
  show(createIncrementalLexer(options).write(source));

test.each([
  ['Let $$x^2$$ be', 'paragraph("Let " m<x^2> " be")'],
  ['$$x^2$$', 'M<x^2>'],
  ['$$x^2$$ is it', 'paragraph(m<x^2> " is it")'],
  ['\\(a\\) and \\[b\\]', 'paragraph(m<a> " and " M<b>)'],
  ['\\[\na\n\\]\nafter', 'M<a> paragraph("after")'],
  ['$$\na\n\n= b\n- c\n$$\nafter', 'M<a\n\n= b\n- c> paragraph("after")'],
  ['text\n$$\nx\n$$\nmore', 'paragraph("text") M<x> paragraph("more")'],
  ['$$ a\n+ b $$', 'M<a\n+ b>'],
  ['$$\nx\n$$ where y', 'M<x> paragraph("where y")'],
  ['The formula: $$\nx\n= 2\n$$ holds', 'paragraph("The formula: " M<x\n= 2> " holds")'],
  ['1. a\n\n   $$\n   x\n   $$\n\n2. \\(y\\)', 'list(paragraph("a") M<x> | paragraph(m<y>))'],
  ['- $$x$$\n- \\[y\\]', 'list(M<x> | M<y>)'],
  ['> $$\n> x\n> $$\n> b\n\nout', 'blockquote(M<x> paragraph("b")) paragraph("out")'],
  ['- a\n  $$\n  x\n\nout', 'list(text("a") M…<x>) paragraph("out")'],
  ['**\\(a|b\\)** [\\(l\\)](u)', 'paragraph(strong(m<a|b>) " " link(m<l>))'],
  ['| a |\n|---|\n| $a|b$ |', 'table("a" / m<a|b>)'],
  ['# $$x$$', 'heading(m<x>)'],
])('reads the formula in %j', (source, expected) => {
  assert.equal(read(source), expected);
});

test.each([
  ['$$ stocks are great\n\nNext', 'paragraph("$$ stocks are great") paragraph("Next")'],
  ['costs $$ and more\n\nnext', 'paragraph("costs $$ and more") paragraph("next")'],
  ['`$$x$$` ``\\(a\\)``', 'paragraph("$$x$$" " " "\\\\(a\\\\)")'],
  ['```sh\necho $$\n```\n$$a$$', '"echo $$" M<a>'],
  ['<b title="$$q$$">', '"<b title=\\"$$q$$\\">"'],
  ['It is $5 and $10, or $x$.', 'paragraph("It is $5 and $10, or " m<x> ".")'],
  ['$5-$10, $ 5$, $5 $', 'paragraph("$5-$10, $ 5$, $5 $")'],
  ['$$$ x', 'paragraph("$$$ x")'],
  ['\\begin{a}', 'paragraph("\\\\begin{a}")'],
  ['a \ue0000\ue001 b', 'paragraph("a \ue0000\ue001 b")'],
])('leaves the text in %j alone', (source, expected) => {
  assert.equal(read(source), expected);
});

test('a single dollar sign is a price unless it is turned on', () => {
  assert.equal(read('$x$ $$y$$', { math: true }), 'paragraph("$x$ " m<y>)');
  assert.equal(read('$x$ [^1]', { footnotes: true }), 'paragraph("$x$ " ^1)');
  assert.equal(read('$$x$$', {}), 'paragraph("$$x$$")');
});

test('numbers notes in the order in which the text mentions them', () => {
  const source =
    'A[^b] c[^a] d[^b].\n\n[^a]: The *note*.\n    $$z$$\n\n    - item\n[^b]: Other\nlazy\n\nEnd';
  assert.equal(
    read(source),
    'paragraph("A" ^1 " c" ^2 " d" ^1 ".") ' +
      'note 2(paragraph("The " em("note") ".") M<z> list(text("item"))) ' +
      'note 1(paragraph("Other\\nlazy")) paragraph("End")',
  );
  assert.equal(read('[^1]: a\n# T'), 'note 1(paragraph("a")) heading("T")');
});

test('an open formula grows, and what is finished keeps its object', () => {
  const stream = createIncrementalLexer(all);
  const before = stream.write('First $$a$$.\n\n$$\nx');
  const after = stream.write(' + y');
  assert.equal(show(before), 'paragraph("First " m<a> ".") M…<x>');
  assert.equal(show(after), 'paragraph("First " m<a> ".") M…<x + y>');
  assert.equal(before[0], after[0]);
  assert.equal(stream.end(), after);
  // The same source again changes nothing.
  assert.equal(stream.update('First $$a$$.\n\n$$\nx + y'), after);
});

test('writes both as HTML', () => {
  const source = 'A \\(a<b\\)[^1]\n\n$$\nx\n$$\n\n[^1]: Note';
  const html =
    '<p>A <code class="language-math math-inline">a&#60;b</code><sup><a href="#fn-1">1</a></sup></p>\n' +
    '<pre><code class="language-math math-display">x</code></pre>\n' +
    '<div class="footnote" id="fn-1"><sup>1</sup>\n<p>Note</p>\n</div>\n';
  assert.equal(new Marked(createMarkdownExtension(all)).parse(source), html);
  assert.equal(new Marked(createIncrementalLexer(all).extension).parse(source), html);
});

// An address, a title and the label of a definition are not text, so their formulas and notes are
// what Marked makes of their source.
test.each([
  '[a]: http://x.y/$$z$$\n\nSee [a].',
  '[a]: /u "the \\(x\\) title"\n\nSee [a].',
  '[a]: https://en.wikipedia.org/wiki/Foo_\\(bar\\)\n\nSee ![a].',
  'See [a] and ![a].\n\n[a]: http://x.y/$$z$$ "the \\(x\\) title"',
  '[a](https://en.wikipedia.org/wiki/Foo_\\(bar\\)) and ![a](/u "the \\(x\\) title")',
  '<https://x.y/\\(z\\)> and https://x.y/\\(z\\)',
  '> - [a]: </u\\[x\\]> "\\*\\(x\\)\\*"\n\n- [a]\n- *[b][A]*\n\n| [a] |\n|---|\n| ![a] |\n| b |',
  '[a]: /u$x$[^1] "one\n$$y$$\ntwo[^1]"\n[a]: /v\n\n[a]',
  '[\\(X  \u0131\\)]: /u\n[\\(x \u0131\\)]: /v',
])('reads the links in %j like Marked', (source) => {
  // Until a link or a definition is complete, it is text that can have a formula or a note.
  const special = /language-math|<sup>|"type":"(?:math|footnote)/;
  for (const options of [{ math: true }, all]) {
    const stream = createIncrementalLexer(options);
    const parser = new Marked(createIncrementalLexer(options).extension);
    for (let end = 1; end <= source.length; end++) {
      const prefix = source.slice(0, end);
      const tokens = stream.write(source.slice(end - 1, end));
      const html = parser.parse(prefix, { async: false });
      assert.equal(html, new Marked(createMarkdownExtension(options)).parse(prefix), prefix);
      assert.deepStrictEqual(tokens.links, marked.lexer(prefix).links, prefix);
      if (!special.test(JSON.stringify(tokens)))
        assert.deepStrictEqual(tokens, marked.lexer(prefix), prefix);
      if (!special.test(html) || end === source.length)
        assert.equal(html, marked.parse(prefix), prefix);
    }
  }
});

test('a link follows the formula in its definition, and all else keeps its object', () => {
  const text =
    'See [a].\n\nSee [b] and $z$.\n\n| [a] | [b] |\n|---|---|\n| [b] | $z$ |\n\n[b]: /v\n[a]: /u$$x';
  const stream = createIncrementalLexer(all);
  const changed = (before: Token[], after: Token[]) =>
    after.filter((token, i) => token !== before[i]).map((token) => token.type);
  const table = (tokens: Token[]) => tokens.find((token) => token.type === 'table') as Tokens.Table;

  const before = stream.write(text);
  const json = JSON.stringify([before, before.links]);
  const after = stream.write('y');
  assert.equal(after.links.a?.href, '/u$$xy');
  assert.deepEqual(changed(before, after), ['paragraph', 'table', 'def']);
  assert.notEqual(table(after).header[0], table(before).header[0]);
  assert.equal(table(after).header[1], table(before).header[1]);
  assert.equal(table(after).rows[0], table(before).rows[0]);
  assert.equal(JSON.stringify([before, before.links]), json);

  const closed = stream.write('$$\n');
  const more = stream.write('[c]: /w');
  assert.deepEqual(new Set(changed(closed, more)), new Set(['def']));
  assert.equal(stream.end(), more);
  assert.equal(stream.update(`${text}y$$\n[c]: /w`), more);
});

test('a quote in a quote has no part of a placeholder in its text', () => {
  // Marked cuts the text of the outer quote at the wrong place.
  const [quote] = createIncrementalLexer(all).write('> > \\(x\\)\n>> \na');
  assert.equal((quote as Tokens.Blockquote).text, '> \\(x\\)\n');
});

test('the rows of a table keep their objects while it grows', () => {
  const stream = createIncrementalLexer(all);
  const [before] = stream.write('| $a$ |\n|---|\n| $b$ |\n') as Token[] as Tokens.Table[];
  const [after] = stream.write('| $c$ |') as Token[] as Tokens.Table[];
  assert.notEqual(after, before);
  assert.equal(after?.header, before?.header);
  assert.equal(after?.rows[0], before?.rows[0]);
});

test('every step reads the same as the whole text, and no placeholder is left', () => {
  assert.ok(checkSyntax(20261227, 400) > 5000);
});
