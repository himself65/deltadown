import { expect, test, vi } from 'vitest';
import { conformance } from '../../deltadown/test/conformance.js';
import { type CodeBlockProps, createMarkdown, html, type TagProps } from '../src/index.js';

const element = (name: string, text: string, attributes: Record<string, string> = {}) => {
  const node = document.createElement(name);
  node.textContent = text;
  for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
  return node;
};

const tags = {
  stock: ({ text, done }: TagProps) => element('b', text, { 'data-done': String(done) }),
  reference: ({ text, attributes }: TagProps) =>
    element('cite', text, { title: attributes.url ?? '' }),
};

test.each(
  conformance((setup) => {
    const root = document.createElement('div');
    const markdown = createMarkdown(root, {
      options: setup.options,
      ...(setup.images && { components: { img: 'img' } }),
      ...(setup.html && { html }),
      ...(setup.tags && { tags }),
    });
    return { element: root, update: markdown.update };
  }),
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
