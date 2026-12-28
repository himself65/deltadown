import { renderToString } from '@vue/server-renderer';
import { expect, test, vi } from 'vitest';
import { createSSRApp, h, nextTick, shallowRef } from 'vue';
import { normal } from '../../deltadown/test/html.js';
import { page } from '../../deltadown/test/samples.js';
import { type DrawPart, html, Markdown, type TagProps } from '../src/index.js';

const text = `${page}

Buy <stock>A&amp;B</stock> or <other>C</other> now[^1]. <kbd>K</kbd> \\(x\\)

<details open><summary>S</summary>T</details>

~~gone~~ and <s>x</s> next to others

> A *quote*

[^1]: A note.

`;
const part: DrawPart = (part, draw) => {
  if (part.kind !== 'element') return undefined;
  if (part.name === 'del') return null;
  if (part.name === 's') return 'words';
  return part.name === 'blockquote' ? h('aside', draw(part.children)) : undefined;
};
const settings = {
  options: { footnotes: true, math: true, tags: { other: {} } },
  tags: { stock: ({ text, done }: TagProps) => h('b', { 'data-done': String(done) }, text) },
  components: { img: 'img' },
  html,
};

test.each([
  ['', {}],
  [', with your parts', { part }],
])('draws on the server, and the browser takes it over without a warning%s', async (_, more) => {
  const warn = vi.spyOn(console, 'warn');
  const error = vi.spyOn(console, 'error');
  const current = shallowRef(text);
  const app = () =>
    createSSRApp({ render: () => h(Markdown, { ...settings, ...more, text: current.value }) });

  const element = document.createElement('div');
  element.innerHTML = await renderToString(app());
  const before = [...element.querySelectorAll('*')];
  const sent = normal(element.innerHTML);
  expect(before.length).toBeGreaterThan(20);
  expect(element.querySelector('b[data-done]')?.textContent).toBe('A&B');

  const client = app();
  client.mount(element);
  expect([...element.querySelectorAll('*')]).toEqual(before);
  expect(normal(element.innerHTML)).toBe(sent);

  const first = element.firstElementChild;
  current.value += 'And **more';
  await nextTick();
  expect(element.firstElementChild).toBe(first);
  expect([...element.querySelectorAll('strong')].at(-1)?.textContent).toBe('more');
  expect(warn).not.toHaveBeenCalled();
  expect(error).not.toHaveBeenCalled();
  client.unmount();
});
