import { createIncrementalLexer } from 'deltadown';
import { closeOpen, ready } from 'deltadown/view';
import type { Tokens } from 'marked';
import { renderToStaticMarkup } from 'react-dom/server';
import { expect, test } from 'vitest';
import { cjk, cjkOptions, page } from '../../deltadown/test/samples.js';
import { Markdown, type TagProps } from '../src/index.js';

const html = (text: string, options = {}) =>
  renderToStaticMarkup(<Markdown options={options}>{text}</Markdown>);

test.each([
  // Marks that are open
  ['a **b', '<p>a <strong>b</strong></p>'],
  ['a **b*', '<p>a <strong>b</strong></p>'],
  ['***a** b', '<p><em><strong>a</strong> b</em></p>'],
  ['**a *b', '<p><strong>a <em>b</em></strong></p>'],
  ['__a', '<p><strong>a</strong></p>'],
  ['~~a', '<p><del>a</del></p>'],
  ['a `b **c', '<p>a <code>b **c</code></p>'],
  ['# a *b', '<h1>a <em>b</em></h1>'],
  ['> - a **b', '<blockquote><ul><li>a <strong>b</strong></li></ul></blockquote>'],
  ['| a |\n| - |\n| **b', cell('<strong>b</strong>')],
  ['[a **b', '<p>a <strong>b</strong></p>'],
  ['[a](https://exa', '<p>a</p>'],
  ['[**a**](https://exa', '<p><strong>a</strong></p>'],
  ['![a **b', '<p>a b</p>'],
  ['[a](https://exa.com "Ti', '<p>a</p>'],
  ['![a](https://exa', '<p>a</p>'],
  ['a <https://exa', '<p>a </p>'],
  ['a <b class="x', '<p>a </p>'],
  ['a <!', '<p>a </p>'],
  ['a <!-', '<p>a </p>'],
  ['a <!-- b > *c*', '<p>a </p>'],
  ['a <!DOCTYPE', '<p>a </p>'],
  ['a <!DOCTYPE html "x', '<p>a </p>'],
  ['a <![CDA', '<p>a </p>'],
  ['a <![CDATA[ b > c', '<p>a </p>'],
  // Marks that are signs
  ['2 * 3', '<p>2 * 3</p>'],
  ['2*3', '<p>2*3</p>'],
  ['snake_case', '<p>snake_case</p>'],
  ['a[0', '<p>a[0</p>'],
  ['[1] a', '<p>[1] a</p>'],
  ['a <b and c', '<p>a &lt;b and c</p>'],
  ['x < y', '<p>x &lt; y</p>'],
  ['a <! b', '<p>a &lt;! b</p>'],
  ['a <!, **b', '<p>a &lt;!, <strong>b</strong></p>'],
  ['a <!-b', '<p>a &lt;!-b</p>'],
  ['a <!b-c', '<p>a &lt;!b-c</p>'],
  ['| a |\n| - |\n| **b |', cell('**b')],
  ['**a\n\nb', '<p>**a</p><p>b</p>'],
  ['Name: ____', '<p>Name: ____</p>'],
  // Marks that wait for the next character
  ['a **', '<p>a </p>'],
  ['a\n-', '<p>a</p>'],
  ['a\n\n---', '<p>a</p>'],
  ['- a\n- ', '<ul><li>a</li></ul>'],
  ['- [x', ''],
  ['1. a\n2', '<ol><li>a</li></ol>'],
  ['1. a\n2.', '<ol><li>a</li></ol>'],
  ['9. a\n1', '<ol start="9"><li>a</li></ol>'],
  ['```j', ''],
  ['```\na\n``', '<pre><code>a\n</code></pre>'],
  // The header of a table, before the line below it
  ['|', ''],
  ['| a', table('a')],
  ['|a', table('a')],
  ['| a | ', table('a')],
  ['| a | b', table('a', 'b')],
  ['|a|b', table('a', 'b')],
  ['| a | b |\n| -', table('a', 'b')],
  ['| a | b |\n| - | - |', table('a', 'b')],
  ['|  | a', table('', 'a')],
  ['| **a** | b **c', table('<strong>a</strong>', 'b <strong>c</strong>')],
  ['| **a | b** |', table('**a', 'b**')],
  ['| `a | b` |', table('`a', 'b`')],
  ['| `a \\| b` | c \\| d', table('<code>a | b</code>', 'c | d')],
  ['Here **is\nit**.\n| a | b', `<p>Here <strong>is\nit</strong>.</p>${table('a', 'b')}`],
  ['- a\n  | b | c', `<ul><li>a${table('b', 'c')}</li></ul>`],
  ['- | b | c |\n  | -', `<ul><li>${table('b', 'c')}</li></ul>`],
  ['> | b | c |\n> | -', `<blockquote>${table('b', 'c')}</blockquote>`],
  // Lines with a pipe that are no header
  ['| a | b |\nc', '<p>| a | b |\nc</p>'],
  ['| a | b |\n| c', '<p>| a | b |\n| c</p>'],
  ['|a| is a size.\n\nb', '<p>|a| is a size.</p><p>b</p>'],
  ['a | b', '<p>a | b</p>'],
  // Text that ends here
  ['42', '<p>42</p>'],
  ['Total:\n42', '<p>Total:\n42</p>'],
  ['See [1]', '<p>See [1]</p>'],
  ['AT&T', '<p>AT&amp;T</p>'],
])('shows %j as %s', (text, expected) => {
  expect(html(text)).toBe(expected);
});

function cell(content: string) {
  return `<table><thead><tr><th>a</th></tr></thead><tbody><tr><td>${content}</td></tr></tbody></table>`;
}

function table(...cells: string[]) {
  const row = cells.map((cell) => `<th>${cell}</th>`).join('');
  return `<table><thead><tr>${row}</tr></thead></table>`;
}

const header =
  '| Company | Growth **in the year** | [Source](https://example.com/a) | `a \\| b` | 5*6 |';
test.each([
  ['at the top', '', ''],
  ['after a line of text', 'Here it is.\n', ''],
  ['in a list item', '- One\n  ', '  '],
  ['in a quote', '> ', '> '],
])('draws the header of a table %s as it arrives', (_, before, indent) => {
  for (const head of [header, header.replaceAll(' | ', '|').replace('| ', '|')]) {
    const heads = (text: string) => html(text).match(/<th>.*?<\/th>/g) ?? [];
    const all = `${before}${head}\n${indent}${'| - '.repeat(5)}|\n`;
    const final = heads(all);
    expect(final).toHaveLength(5);
    let cells = 0;
    for (let end = before.length + 3; end < all.length; end++) {
      const now = heads(all.slice(0, end));
      // Only the last cell can still change, and no cell goes away.
      expect(now.slice(0, -1)).toEqual(final.slice(0, now.length - 1));
      expect(now.length).toBeGreaterThanOrEqual(Math.max(cells, 1));
      cells = now.length;
    }
    expect(html(all.slice(0, -1))).toBe(html(all));
  }
});

test('a line with pipes that is no table ends as text', () => {
  const text = '| a | **b** |';
  expect(html(text)).toBe(table('a', '<strong>b</strong>'));
  const last = renderToStaticMarkup(<Markdown parseIncompleteMarkdown={false}>{text}</Markdown>);
  expect(last).toBe('<p>| a | <strong>b</strong> |</p>');
});

test('keeps tags and formulas with a pipe in one cell of a header', () => {
  const options = { math: { singleDollar: true }, tags: { stock: {} } };
  expect(html('| <stock>A|B</stock> | $x|y$ | <stock>C|', options)).toBe(
    table('A|B', '<code>$x|y$</code>', 'C|'),
  );
});

test.each([
  ['a paragraph', 'Use '],
  ['a list item', '- Use '],
  ['a table cell', '| a |\n| - |\n| Use '],
])('hides `<!` in %s only while it can become HTML', (_, before) => {
  const hidden = html(before);
  /** What is shown after each character. Spaces at the end of an item or a cell come later. */
  const steps = (rest: string) =>
    Array.from(rest, (character, i) => [character, html(before + rest.slice(0, i + 1))] as const)
      .filter(([character]) => character !== ' ')
      .map(([, shown]) => shown.replace(/Use (?=<)/, 'Use'));
  const nothing = hidden.replace(/Use (?=<)/, 'Use');
  const text = '<! to **negate** it.';
  const shown = steps(text);
  expect(shown.slice(0, 2)).toEqual([nothing, nothing]);
  for (const step of shown.slice(2)) expect(step).toContain('Use &lt;! t');
  for (const open of ['<!-- a comment', '<!DOCTYPE html', '<![CDATA[ data'])
    expect(new Set(steps(open))).toEqual(new Set([nothing]));
});

test('opens emphasis next to Chinese text when the grammar does', () => {
  expect(html('这是**“引号', cjkOptions)).toBe('<p>这是<strong>“引号</strong></p>');
  expect(html('这是**“引号')).toBe('<p>这是**“引号</p>');
  expect(html('这是**重点')).toBe('<p>这是<strong>重点</strong></p>');
});

/** Every character that is shown, with the elements around it. */
function shown(html: string): string[] {
  const out: string[] = [];
  const path: { label: string; children: number }[] = [{ label: '', children: 0 }];
  for (const [all, close, name] of html.matchAll(/<(\/?)([a-z0-9]+)[^>]*>|&[a-z#0-9]+;|[\s\S]/g)) {
    const place = path
      .map(({ label }) => label)
      .filter(Boolean)
      .join('/');
    if (!name) {
      if (all.trim()) out.push(all + place);
    } else if (/^(?:br|hr|input)$/.test(name)) out.push(name + place);
    else if (close) path.pop();
    else {
      const parent = path.at(-1);
      if (parent) parent.children++;
      // A link is plain text until its address is there, and an item gets paragraphs late.
      const label = /^(?:a|p|tbody)$/.test(name) ? '' : name;
      const nth = /^(?:li|tr|td|th)$/.test(name) ? parent?.children : '';
      path.push({ label: `${label}${String(nth)}`, children: 0 });
    }
  }
  return out;
}

test.each([
  ['page', page, {}],
  ['cjk', cjk, cjkOptions],
])('what is shown of %s stays as it is', (_, text, options) => {
  const final = shown(html(text, options));
  const changed: string[] = [];
  for (let end = 1; end < text.length; end++) {
    const now = shown(html(text.slice(0, end), options));
    if (now.some((character, i) => character !== final[i]))
      changed.push(text.slice(0, end).slice(-12));
  }
  // Marked itself cannot know these before the next character or line.
  const known = /(?:^|\n)(?:S|Se|Set|Setu|Setup\n?=*)$|\n1$|\]$|!\[?$|&[a-z]*$/;
  expect(changed.filter((end) => !known.test(end))).toEqual([]);
});

test('keeps the tokens of a text that has nothing open', () => {
  const stream = createIncrementalLexer();
  const tokens = stream.update(page);
  expect(ready(page)).toBe(page.length);
  expect(closeOpen(tokens)).toBe(tokens);
});

test('changes only the last block, and only on the way to the open mark', () => {
  const stream = createIncrementalLexer();
  const tokens = stream.write('# A\n\n- one *1*\n- two *2* and **three');
  const closed = closeOpen(tokens);
  expect(closed.slice(0, -1)).toEqual(tokens.slice(0, -1));
  expect(closed[0]).toBe(tokens[0]);
  const [before, after] = [tokens, closed].map((list) => list.at(-1) as Tokens.List | undefined);
  const bold = (list: Tokens.List) =>
    (list.items[1]?.tokens[0] as Tokens.Text | undefined)?.tokens?.[1];
  if (before?.type !== 'list' || after?.type !== 'list') throw new Error('Expected lists');
  expect(after.items[0]).toBe(before.items[0]);
  expect(bold(after)).toBeDefined();
  expect(bold(after)).toBe(bold(before));
  expect(stream.end()).toBe(tokens);
});

test('draws a tag that is still arriving if you want it', () => {
  const seen: TagProps[] = [];
  const Source = (props: TagProps) => {
    seen.push(props);
    return <cite>{props.pending ? '…' : props.text}</cite>;
  };
  const draw = (text: string, props = {}) =>
    renderToStaticMarkup(
      <Markdown
        options={{ tags: { source: { attributes: ['url', 'title'] } } }}
        tags={{ source: Source }}
        {...props}
      >
        {text}
      </Markdown>,
    );
  const text = 'Up 4% <source url="/a" title="b';
  expect(draw(text)).toBe('<p>Up 4% </p>');
  expect(draw(text, { pendingTags: true })).toBe('<p>Up 4% <cite>…</cite></p>');
  const attributes = { url: '/a' };
  expect(seen).toEqual([{ name: 'source', text: '', attributes, done: false, pending: true }]);
  expect(draw(text, { pendingTags: true, parseIncompleteMarkdown: false })).toBe('<p>Up 4% </p>');
  expect(draw(`${text}">c`, { pendingTags: true })).toBe('<p>Up 4% <cite>c</cite></p>');
  expect(seen.at(-1)).not.toHaveProperty('pending');
});
