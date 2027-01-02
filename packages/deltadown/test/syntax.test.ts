import assert from 'node:assert/strict';
import {
  createIncrementalLexer,
  createMarkdownExtension,
  isFootnote,
  isFootnoteReference,
  isMath,
  type MarkdownOptions,
} from 'deltadown';
import { Marked, type Token, type Tokens } from 'marked';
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

test.each([
  ['![The $$E=mc^2$$ plot](/u)', 'The E=mc^2 plot'],
  ['![The $$E=mc^2$$ plot][a]\n\n[a]: /u', 'The E=mc^2 plot'],
  ['![Plot[^1]](/u)\n\n[^1]: Note', 'Plot'],
  ['![Plot[^1]][a]\n\n[a]: /u\n[^1]: Note', 'Plot'],
  ['![**The \\(x\\)** and \\[y\\]*[^b]* in ![$z$[^1]](/v)](/u)', 'The x and y in z'],
  ['- | ![$a<b$ & "$c$" $d &lt; e$](/u) |\n  |---|', 'a&lt;b &amp; &quot;c&quot; d &lt; e'],
])('the alternative text in %j has no HTML', (source, alt) => {
  const complete = new Marked(createMarkdownExtension(all));
  const stream = new Marked(createIncrementalLexer(all).extension);
  for (let end = 1; end <= source.length; end++) {
    const prefix = source.slice(0, end);
    assert.equal(stream.parse(prefix), complete.parse(prefix), prefix);
  }
  const html = stream.parse(source, { async: false });
  assert.ok(html.includes(`<img src="/u" alt="${alt}">`), html);
});

const formula = (text: string) => `<code class="language-math math-inline">${text}</code>`;
const mention = '<sup><a href="#fn-1">1</a></sup>';

test('an image of the application has text in `alt`, and HTML in its caption', () => {
  const syntax = createMarkdownExtension(all);
  const figure: typeof syntax = {
    renderer: {
      image({ tokens }) {
        const alt = this.parser.parseInline(tokens, this.parser.textRenderer);
        return `<img alt="${alt}"><i>${this.parser.parseInline(tokens)}</i>`;
      },
    },
  };
  const source = '$a$[^1] ![*$b$*[^1]](/u) $c$[^1]\n\n[^1]: \\(d\\)';
  const html =
    `<p>${formula('a')}${mention} ` +
    `<img alt="b"><i><em>${formula('b')}</em>${mention}</i> ${formula('c')}${mention}</p>\n` +
    `<div class="footnote" id="fn-1"><sup>1</sup>\n<p>${formula('d')}</p>\n</div>\n`;
  for (const app of [new Marked(syntax, figure), new Marked(figure, syntax)]) {
    assert.equal(app.parse(source), html);
    assert.equal(app.parser(createIncrementalLexer(all).write(source)), html);
  }
});

/** The first line of a block as text, as for the `id` of a heading. */
function firstLine(
  this: { parser: InstanceType<Marked['Parser']> },
  { tokens }: { tokens: Token[] },
): string {
  const [first] = tokens;
  const line = first && 'tokens' in first ? first.tokens : tokens;
  return this.parser.parseInline(line ?? tokens, this.parser.textRenderer);
}

test.each([
  '# The $x$[^1] law',
  'The $x$[^1] law',
  '> The $x$[^1] law',
  '- The $x$[^1] law',
  '| The $x$[^1] law |\n|---|',
])('a renderer of the application gets the text of %j', (source) => {
  const syntax = createMarkdownExtension(all);
  const own: typeof syntax = {
    renderer: {
      blockquote: firstLine,
      heading: firstLine,
      listitem: firstLine,
      paragraph: firstLine,
      tablecell: firstLine,
    },
  };
  for (const app of [new Marked(syntax, own), new Marked(own, syntax)]) {
    assert.match(app.parse(source, { async: false }), /The x law/);
    assert.match(app.parser(createIncrementalLexer(all).write(source)), /The x law/);
  }
});

test('a text has no formula and no note of the application', () => {
  const syntax = createMarkdownExtension(all);
  const own: typeof syntax = {
    extensions: [
      { name: 'math', renderer: () => '<math>' },
      { name: 'footnoteReference', renderer: () => '<note>' },
    ],
  };
  const html = new Marked(syntax, own).parse('$a$[^1] ![$a$[^1]](/u)');
  assert.equal(html, '<p><math><note> <img src="/u" alt="a"></p>\n');
});

test('a text is the same with a copy of Marked', async () => {
  const copy = (await import(`${import.meta.resolve('marked')}?copy`)) as { Marked: typeof Marked };
  assert.notEqual(copy.Marked, Marked);
  const { TextRenderer } = new copy.Marked();
  const app = new copy.Marked(createMarkdownExtension(all), {
    renderer: {
      heading({ tokens }) {
        return this.parser.parseInline(tokens, new TextRenderer());
      },
    },
  });
  assert.equal(app.parse('# The $x$ law'), 'The x law');
  assert.equal(app.parse('![The $x$ law](/u)'), '<p><img src="/u" alt="The x law"></p>\n');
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

test('every step reads the same as the whole text', () => {
  assert.ok(checkSyntax(20261227, 400) > 5000);
});
