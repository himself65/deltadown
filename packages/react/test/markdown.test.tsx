/* oxlint-disable @eslint-react/no-array-index-key -- Nothing moves in these lists. */
import { createIncrementalLexer } from 'deltadown';
import { Marked, type Token, type Tokens } from 'marked';
import { act, type ReactNode } from 'react';
import { createRoot, hydrateRoot } from 'react-dom/client';
import { renderToStaticMarkup, renderToString } from 'react-dom/server';
import { afterEach, expect, test, vi } from 'vitest';
import { normal } from '../../deltadown/test/html.js';
import { cjk, cjkOptions, page } from '../../deltadown/test/samples.js';
import { type DrawToken, Markdown, type TagProps } from '../src/index.js';

vi.stubGlobal('IS_REACT_ACT_ENVIRONMENT', true);

const html = (node: ReactNode) => renderToStaticMarkup(node);

function mount() {
  const element = document.createElement('div');
  const root = createRoot(element);
  return {
    element,
    draw: (node: ReactNode) => {
      act(() => {
        root.render(node);
      });
    },
  };
}

afterEach(() => vi.restoreAllMocks());

test('draws what Marked draws', () => {
  const drawn = html(<Markdown components={{ img: 'img' }}>{page}</Markdown>);
  expect(normal(drawn)).toBe(normal(new Marked().parse(page) as string));
});

test.each([
  ['page', page, {}],
  ['cjk', cjk, cjkOptions],
])('draws every prefix of %s like a new component would', (_, text, options) => {
  const stream = mount();
  for (let end = 1; end <= text.length; end += 3) {
    const part = text.slice(0, end);
    for (const incomplete of [false, true]) {
      const node = (
        <Markdown options={options} parseIncompleteMarkdown={incomplete}>
          {part}
        </Markdown>
      );
      stream.draw(node);
      expect(normal(stream.element.innerHTML)).toBe(normal(html(node)));
    }
  }
});

const counts = new Map<string, number>();
const count = (name: string) => counts.set(name, (counts.get(name) ?? 0) + 1);

function P(props: { children?: ReactNode }) {
  count('p');
  return <p {...props} />;
}

function Tr(props: { children?: ReactNode }) {
  count('tr');
  return <tr {...props} />;
}

function Li(props: { children?: ReactNode }) {
  count('li');
  return <li {...props} />;
}

test('does not draw a finished part again', () => {
  const start = 'One.\n\nTwo.\n\n- a\n- b\n\n| a |\n| - |\n| 1 |\n| 2 |\n';
  const stream = mount();
  // Objects written in place are new in each render. Their entries are not.
  const show = (text: string) => {
    stream.draw(<Markdown components={{ p: P, tr: Tr, li: Li }}>{text}</Markdown>);
  };
  show(start);
  const nodes = [...stream.element.querySelectorAll('p, tr, li')];
  counts.clear();
  let text = start;
  for (const chunk of ['| 3', ' |\n', '\nThe', ' end', ' of **it']) {
    text += chunk;
    show(text);
  }
  expect([...counts]).toEqual([
    ['tr', 1],
    ['p', 3],
  ]);
  expect([...stream.element.querySelectorAll('p, tr, li')].slice(0, nodes.length)).toEqual(nodes);
});

test('keeps the element when its closing marks arrive', () => {
  const stream = mount();
  stream.draw(<Markdown>{'a **bold'}</Markdown>);
  const strong = stream.element.querySelector('strong');
  expect(strong?.textContent).toBe('bold');
  stream.draw(<Markdown>{'a **bold** move'}</Markdown>);
  expect(stream.element.querySelector('strong')).toBe(strong);
});

test('takes the tokens of a stream', () => {
  const stream = createIncrementalLexer();
  stream.write('a **b');
  expect(html(<Markdown tokens={stream.write('** c')} />)).toBe('<p>a <strong>b</strong> c</p>');
});

test('follows text that is replaced', () => {
  const stream = mount();
  for (const text of ['# One\n\ntwo', '# One\n\n2', '', 'Three', '# One\n\ntwo']) {
    stream.draw(<Markdown>{text}</Markdown>);
    expect(stream.element.innerHTML).toBe(html(<Markdown>{text}</Markdown>));
  }
});

test('works on the server', () => {
  const error = vi.spyOn(console, 'error');
  const element = document.createElement('div');
  element.innerHTML = renderToString(<Markdown>{page}</Markdown>);
  act(() => void hydrateRoot(element, <Markdown>{page}</Markdown>));
  expect(error).not.toHaveBeenCalled();
});

function Stock({ text, done }: TagProps) {
  return <b data-done={done}>{text}</b>;
}

function Reference({ text, attributes }: TagProps) {
  return <cite title={attributes.url}>{text}</cite>;
}

test('draws another element in place of one', () => {
  const drawn = html(<Markdown components={{ h1: 'h2', em: 'i' }}>{'# A *b*'}</Markdown>);
  expect(drawn).toBe('<h2>A <i>b</i></h2>');
});

test('draws your tags with your components', () => {
  const show = (text: string) =>
    html(
      <Markdown
        tags={{ stock: Stock, reference: Reference }}
        options={{ tags: { reference: { attributes: ['url'] } } }}
      >
        {text}
      </Markdown>,
    );
  expect(show('Buy <sto')).toBe('<p>Buy </p>');
  expect(show('Buy <stock>AA')).toBe('<p>Buy <b data-done="false">AA</b></p>');
  expect(show('Buy <stock>A&amp;B</stock>.')).toBe('<p>Buy <b data-done="true">A&amp;B</b>.</p>');
  expect(show('<reference url="/a?b=1&amp;c=2">*1*</reference>')).toBe(
    '<p><cite title="/a?b=1&amp;c=2">*1*</cite></p>',
  );
});

test('shows the text of a tag that has no component', () => {
  const options = { tags: { stock: {} } };
  expect(html(<Markdown options={options}>{'<stock>AAPL</stock>'}</Markdown>)).toBe('<p>AAPL</p>');
});

test.each([
  ['[a](javascript:alert(1))', '<p>a</p>'],
  ['[a](&#106;avascript:alert(1))', '<p>a</p>'],
  ['[a](data:text/html,x)', '<p>a</p>'],
  ['[a](vbscript:x)', '<p>a</p>'],
  ['[a](HTTPS://example.com)', '<p><a href="HTTPS://example.com">a</a></p>'],
  ['[a](/b:c)', '<p><a href="/b:c">a</a></p>'],
  ['[a](#b)', '<p><a href="#b">a</a></p>'],
  ['<me@example.com>', '<p><a href="mailto:me@example.com">me@example.com</a></p>'],
  ['![a *b*](https://example.com/c.png)', '<p>a b</p>'],
  ['a <img src=x onerror=alert(1)>', '<p>a &lt;img src=x onerror=alert(1)&gt;</p>'],
  ['<script>alert(1)</script>', '<p>&lt;script&gt;alert(1)&lt;/script&gt;</p>'],
  ['a<br/>b', '<p>a<br/>b</p>'],
])('is safe with %s', (text, expected) => {
  expect(html(<Markdown parseIncompleteMarkdown={false}>{text}</Markdown>)).toBe(expected);
});

test('draws any token your way', () => {
  const token: DrawToken = (token, draw) => {
    if (token.type === 'mark') return <mark>{token.text}</mark>;
    if (token.type === 'em') return draw(token.tokens ?? []);
    if (token.type === 'del') return null;
    if (token.type === 'text' && !token.tokens && token.raw === '$A') return <b>A</b>;
    if (token.type !== 'table') return undefined;
    const { header, rows } = token as Tokens.Table;
    return (
      <dl>
        {rows.flat().map((cell, i) => (
          <dd key={i} title={header[i]?.text}>
            {draw(cell.tokens)}
          </dd>
        ))}
      </dl>
    );
  };
  expect(html(<Markdown token={token}>{'> - a *b* ~~c~~ **$A**'}</Markdown>)).toBe(
    '<blockquote><ul><li>a b  <strong><b>A</b></strong></li></ul></blockquote>',
  );
  expect(html(<Markdown token={token}>{'| x |\n| - |\n| 1 *2* **3** |'}</Markdown>)).toBe(
    '<dl><dd title="x">1 2 <strong>3</strong></dd></dl>',
  );
  // Tokens that you add yourself, such as marked words.
  const own = { type: 'mark', raw: 'b', text: 'b' };
  const tokens: Token[] = [{ type: 'paragraph', raw: 'b', text: 'b', tokens: [own] }];
  expect(html(<Markdown tokens={tokens} token={token} />)).toBe('<p><mark>b</mark></p>');
  expect(html(<Markdown tokens={tokens} />)).toBe('<p></p>');
});

test('asks for a finished token once', () => {
  const asked: string[] = [];
  const token: DrawToken = (token) => {
    if (token.type === 'strong') asked.push(token.raw);
    return undefined;
  };
  const stream = mount();
  for (const text of ['**a**\n\nb', '**a**\n\nb **c**', '**a**\n\nb **c** d'])
    stream.draw(
      <Markdown token={token} parseIncompleteMarkdown={false}>
        {text}
      </Markdown>,
    );
  expect(asked.filter((raw) => raw === '**a**')).toHaveLength(1);
});

test('asks for the items of a list and for notes too', () => {
  const token: DrawToken = (token, draw) => {
    if (token.type === 'list_item')
      return token.raw.includes('b') ? null : <dd>{draw(token.tokens ?? [])}</dd>;
    return token.type === 'footnote' ? <dt>{draw(token.tokens ?? [])}</dt> : undefined;
  };
  const text = '- a\n- b\n\nc[^1]\n\n[^1]: d';
  const drawn = html(
    <Markdown token={token} options={{ footnotes: true }}>
      {text}
    </Markdown>,
  );
  expect(drawn).toContain('<ul><dd>a</dd></ul>');
  expect(drawn).toContain('<ol><dt><p>d');
});

test('reused blocks follow changes to their position, component and custom renderer', () => {
  const view = mount();
  const tokens = new Marked().lexer('First\n\nSecond');
  const first = tokens[0];
  const last = tokens.at(-1);
  if (!first || !last) throw Error('Expected two paragraphs');
  const block = vi.fn<(token: Token) => ReactNode | undefined>();
  view.draw(<Markdown tokens={tokens} block={block} />);
  const node = view.element.querySelector('p');
  block.mockClear();
  view.draw(<Markdown tokens={[...tokens]} block={block} />);
  expect(block).toHaveBeenCalledWith(first);
  expect(view.element.querySelector('p')).toBe(node);
  view.draw(<Markdown tokens={[...tokens]} block={block} components={{ p: 'aside' }} />);
  expect(view.element.innerHTML).toBe('<aside>First</aside><aside>Second</aside>');
  view.draw(<Markdown tokens={[last, first, first]} block={block} />);
  expect(view.element.innerHTML).toBe('<p>Second</p><p>First</p><p>First</p>');
  block.mockImplementation((token) => (token === first ? <b>custom</b> : undefined));
  view.draw(<Markdown tokens={[last, first]} block={block} />);
  expect(view.element.innerHTML).toBe('<p>Second</p><b>custom</b>');
});

test('custom token renderers see spaces and definitions even after a plain render', () => {
  const view = mount();
  const tokens = new Marked().lexer('First\n\n[id]: /url');
  view.draw(<Markdown tokens={tokens} />);
  expect(view.element.innerHTML).toBe('<p>First</p>');
  const show: DrawToken = (token) =>
    token.type === 'space' || token.type === 'def' ? <i>{token.type}</i> : undefined;
  view.draw(<Markdown tokens={tokens} token={show} />);
  expect(view.element.innerHTML).toBe('<p>First</p><i>space</i><i>def</i>');
  view.draw(<Markdown tokens={tokens} />);
  expect(view.element.innerHTML).toBe('<p>First</p>');
});

test('a settled paragraph sees a footnote become available and disappear', () => {
  const view = mount();
  const source = 'Claim[^note]\n\nEnd';
  const draw = (text: string) => {
    view.draw(<Markdown options={{ footnotes: true }}>{text}</Markdown>);
  };
  draw(source);
  const first = view.element.querySelector('p');
  expect(first?.textContent).toBe('Claim[^note]');
  draw(source + '\n\n[^note]: explanation');
  expect(view.element.querySelector('p')).toBe(first);
  const id = view.element.querySelector('li')?.id;
  if (!id) throw Error('Expected a footnote');
  expect(first?.querySelector('sup a')?.getAttribute('href')).toBe(`#${id}`);
  draw(source);
  expect(view.element.querySelector('p')?.textContent).toBe('Claim[^note]');
});
