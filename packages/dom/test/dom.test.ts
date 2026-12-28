import { expect, test, vi } from 'vitest';
import { conformance } from '../../deltadown/test/conformance.js';
import {
  type CodeBlockProps,
  createMarkdown,
  type DrawPart,
  html,
  type TagProps,
} from '../src/index.js';

const element = (name: string, text: string, attributes: Record<string, string> = {}) => {
  const node = document.createElement(name);
  node.textContent = text;
  for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
  return node;
};

const tags = {
  stock: ({ text, done }: TagProps, last?: Element) => {
    const node = last ?? element('b', '');
    node.textContent = text;
    node.setAttribute('data-done', String(done));
    return node;
  },
  reference: ({ text, attributes }: TagProps) =>
    element('cite', text, { title: attributes.url ?? '' }),
};

test.each(
  [undefined, () => undefined].flatMap((part) =>
    conformance((setup) => {
      const root = document.createElement('div');
      const markdown = createMarkdown(root, {
        part,
        options: setup.options,
        ...(setup.images && { components: { img: 'img' } }),
        ...(setup.html && { html }),
        ...(setup.tags && { tags }),
        pendingTags: setup.pendingTags,
      });
      return { element: root, update: markdown.update };
    }),
  ),
)('%s', (_, run) => run());

test('takes chunks, and shows open marks as they are at the end', () => {
  const root = document.createElement('div');
  const markdown = createMarkdown(root);
  markdown.write('a **b');
  markdown.write('old');
  expect(root.innerHTML).toBe('<p>a <strong>bold</strong></p>');
  markdown.end();
  expect(root.innerHTML).toBe('<p>a **bold</p>');
});

test('adds to a text node and keeps it', () => {
  const root = document.createElement('div');
  const markdown = createMarkdown(root);
  markdown.write('One');
  const node = root.firstChild?.firstChild;
  markdown.write(' two');
  expect(root.firstChild?.firstChild).toBe(node);
  expect(node?.textContent).toBe('One two');
});

test('adds to a block of code without writing it again', () => {
  const root = document.createElement('div');
  const markdown = createMarkdown(root);
  markdown.write('```js\nconst a');
  const node = root.querySelector('code')?.firstChild as Text;
  const replaced = vi.spyOn(node, 'replaceData');
  markdown.write(' = 1;');
  expect(node.data).toBe('const a = 1;\n');
  expect(replaced).toHaveBeenCalledExactlyOnceWith(7, 1, ' = 1;\n');
});

test('gives a component its last element, and only when something changed', () => {
  const root = document.createElement('div');
  const calls: [string, boolean][] = [];
  const codeBlock = ({ code, done }: CodeBlockProps, last?: Element) => {
    calls.push([code, done]);
    const node = last ?? document.createElement('code-view');
    node.textContent = code;
    return node;
  };
  const markdown = createMarkdown(root, { components: { codeBlock } });
  markdown.write('```js\na');
  const block = root.firstChild;
  markdown.write('b\n```\n');
  markdown.write('\nText');
  expect(root.firstChild).toBe(block);
  expect(calls).toEqual([
    ['a', false],
    ['ab', true],
  ]);
});

test('draws another element in place of one, with what is in it', () => {
  const root = document.createElement('div');
  const a = ({ href }: { href: string }) => element('a', '', { href, target: '_blank' });
  const markdown = createMarkdown(root, { components: { h1: 'h2', a } });
  markdown.update('# A [*b*](/c)', false);
  expect(root.innerHTML).toBe('<h2>A <a href="/c" target="_blank"><em>b</em></a></h2>');
  const strong = root.querySelector('em');
  markdown.update('# A [*b*](/d)', false);
  expect(root.innerHTML).toBe('<h2>A <a href="/d" target="_blank"><em>b</em></a></h2>');
  expect(root.querySelector('em')).toBe(strong);
});

/** Draws a quote as a box, a word as a chip, and leaves out what is deleted. */
const part: DrawPart = (part, draw, last) => {
  if (part.kind === 'text') return part.text === '$A' ? element('mark', 'A') : undefined;
  if (part.kind !== 'element') return undefined;
  if (part.name === 'del') return null;
  if (part.name !== 'blockquote') return undefined;
  const box = last ?? element('aside', '');
  const inside = box.firstElementChild ?? box.appendChild(element('div', ''));
  draw(inside, part.children);
  return box;
};

test('draws any part your way', () => {
  const root = document.createElement('div');
  const markdown = createMarkdown(root, { part, tags });
  markdown.update('a *b* ~~c~~ **$A** <stock>D</stock>\n\n> q *r*', false);
  expect(root.innerHTML).toBe(
    '<p>a <em>b</em>  <strong><mark>A</mark></strong> <b data-done="true">D</b></p>' +
      '<aside><div><p>q <em>r</em></p></div></aside>',
  );
  markdown.update('a ~~c~~', false);
  expect(root.innerHTML).toBe('<p>a </p>');
});

test('draws every prefix with your parts like new', () => {
  const text =
    'a *b* ~~c~~ **$A**\n\n> q *r* ~~s~~\n>\n> - $A\n\n~~x~~\n\n> y\n\n<stock>D</stock> z';
  const root = document.createElement('div');
  const markdown = createMarkdown(root, { part });
  for (let i = 1; i <= text.length; i++) {
    markdown.update(text.slice(0, i));
    const fresh = document.createElement('div');
    createMarkdown(fresh, { part }).update(text.slice(0, i));
    expect(root.innerHTML, text.slice(0, i)).toBe(fresh.innerHTML);
  }
});

test('keeps what is in your part, and asks for a finished one once', () => {
  const root = document.createElement('div');
  const asked: string[] = [];
  const markdown = createMarkdown(root, {
    part: (view, draw, last) => {
      if (view.kind === 'element') asked.push(view.name);
      return part(view, draw, last);
    },
  });
  markdown.write('# A\n\n> *q* r');
  const [box, word] = [root.querySelector('aside'), root.querySelector('em')];
  markdown.write(' s');
  expect(root.querySelector('aside')).toBe(box);
  expect(root.querySelector('em')).toBe(word);
  expect(box?.textContent).toBe('q r s');
  markdown.write('\n\nText');
  markdown.write(' more');
  expect(asked.filter((name) => name === 'h1')).toHaveLength(1);
});

test('draws what your function left out before', () => {
  const Code = ({ code }: CodeBlockProps, last?: Element) => {
    const node = last ?? document.createElement('pre');
    node.setAttribute('title', code);
    return node;
  };
  const cases: [DrawPart, string, string][] = [
    [(part) => (part.kind === 'text' && part.text === 'a' ? null : undefined), 'a', 'a b'],
    [
      (part) => (part.kind === 'code' && !part.props.done ? null : undefined),
      '```\na',
      '```\na\n```',
    ],
    [
      (part) => (part.kind === 'tag' && !part.props.done ? null : undefined),
      '<stock>D',
      '<stock>D</stock>',
    ],
    [
      (part) =>
        part.kind === 'element' && part.name === 'ul' && part.children.length < 2
          ? null
          : undefined,
      '- a',
      '- a\n- b\n- c',
    ],
  ];
  for (const [part, before, text] of cases)
    for (const components of [{}, { codeBlock: Code }]) {
      const root = document.createElement('div');
      const markdown = createMarkdown(root, { part, tags, components });
      markdown.update(before);
      expect(root.textContent).toBe('');
      markdown.update(text, false);
      const fresh = document.createElement('div');
      createMarkdown(fresh, { part, tags, components }).update(text, false);
      expect(root.innerHTML).toBe(fresh.innerHTML);
      expect(root.innerHTML).not.toBe('');
      markdown.update(before);
      expect(root.textContent).toBe('');
    }
});

test('keeps your element for words that did not change', () => {
  const root = document.createElement('div');
  const asked = vi.fn<DrawPart>((part) =>
    part.kind === 'text' && part.text === '$A ' ? element('mark', 'A') : undefined,
  );
  const markdown = createMarkdown(root, { part: asked });
  markdown.write('\\$A **b** c');
  const mark = root.querySelector('mark');
  markdown.write(' d');
  expect(root.querySelector('mark')).toBe(mark);
  expect(
    asked.mock.calls.filter(([part]) => part.kind === 'text' && part.text === '$A '),
  ).toHaveLength(1);
});
