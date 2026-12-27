import { isServer, renderToString } from '@solidjs/web';
import { createComponent } from 'solid-js';
import { expect, test } from 'vitest';
import { page } from '../../deltadown/test/samples.js';
import { html, Markdown, type MarkdownProps } from '../src/index.js';
import { element } from './element.js';

/** Without the marks that Solid needs to find its elements again. */
const draw = (props: MarkdownProps) =>
  renderToString(() => createComponent(Markdown, props))
    .replace(/ _hk="?[^\s">]*"?/g, '')
    .replace(/<!--[\s\S]*?-->/g, '');

test('uses the files of Solid for the server', () => {
  expect(isServer).toBe(true);
});

test('draws on the server', () => {
  expect(draw({ text: '# A & B\n\n- [x] a **bold' })).toBe(
    '<h1>A &amp; B</h1><ul class="contains-task-list"><li class="task-list-item">' +
      '<input type="checkbox" disabled checked /> a <strong>bold</strong></li></ul>',
  );
  expect(draw({ text: 'a **bold', streaming: false })).toBe('<p>a **bold</p>');
  expect(draw({ text: page })).toContain('<td style="text-align:right">');
});

test('draws components, tags and HTML on the server', () => {
  const text = '<stock>A&lt;B</stock> <kbd onclick="x()">K</kbd> ![c](/c.png)\n\n```js\na < b\n```';
  const drawn = draw({
    text,
    html,
    tags: { stock: (props) => element('b', { title: props.name, children: props.text }) },
    components: {
      img: 'img',
      codeBlock: (props) => element('code-view', { children: `${props.language}:${props.code}` }),
    },
  });
  expect(drawn).toBe(
    '<p><b title="stock">A&lt;B</b> <kbd>K</kbd> <img src="/c.png" alt="c" /></p>' +
      '<code-view>js:a &lt; b</code-view>',
  );
});

test('shows HTML and unsafe links as text on the server', () => {
  expect(draw({ text: '<script>alert(1)</script>' })).toBe(
    '<p>&lt;script>alert(1)&lt;/script></p>',
  );
  expect(draw({ text: '[a](javascript:alert(1)) ![b](/b.png)' })).toBe('<p>a b</p>');
});
