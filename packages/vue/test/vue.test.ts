import { afterEach, expect, test, vi } from 'vitest';
import { type Component, createApp, defineComponent, h, nextTick, reactive, shallowRef } from 'vue';
import { conformance } from '../../deltadown/test/conformance.js';
import {
  type CodeBlockProps,
  type DrawPart,
  html,
  Markdown,
  type MathProps,
  type TagProps,
} from '../src/index.js';

const tags: Record<string, Component> = {
  stock: ({ text, done }: TagProps) => h('b', { 'data-done': String(done) }, text),
  reference: ({ text, attributes }: TagProps) => h('cite', { title: attributes.url }, text),
};

type Props = InstanceType<typeof Markdown>['$props'];

/** Vue only warns, and a warning is a mistake here. */
const warn = vi.spyOn(console, 'warn');
afterEach(() => {
  expect(warn).not.toHaveBeenCalled();
  warn.mockClear();
});

/** `settings` runs with every render, as objects in a template do. */
function mount(settings: () => Omit<Props, 'text'> = () => ({})) {
  const element = document.createElement('div');
  const props = shallowRef<Props>({ text: '' });
  const app = createApp({ render: () => h(Markdown, { ...settings(), ...props.value }) });
  app.mount(element);
  return {
    element,
    async update(text: string, streaming = true) {
      props.value = { text, streaming };
      await nextTick();
    },
    unmount: () => {
      app.unmount();
    },
  };
}

/** Without the empty comments around the parts. */
const inside = (element: Element) => element.innerHTML.replace(/<!--.*?-->/g, '');

test.each(
  [undefined, () => undefined].flatMap((part) =>
    conformance((setup) =>
      mount(() => ({
        ...(part && { part }),
        ...(setup.options && { options: { ...setup.options } }),
        ...(setup.images && { components: { img: 'img' } }),
        ...(setup.html && { html }),
        ...(setup.tags && { tags: { ...tags } }),
        ...(setup.pendingTags && { pendingTags: true }),
      })),
    ),
  ),
)('%s', (_, run) => run());

test('does not draw a finished part again, also with new objects that say the same', async () => {
  const drawn: string[] = [];
  const count = (name: string): Component =>
    defineComponent({
      setup: (_, { slots }) => {
        return () => {
          drawn.push(name);
          return h(name, slots.default?.());
        };
      },
    });
  const [p, li, td] = [count('p'), count('li'), count('td')];
  const markdown = mount(() => ({
    options: { math: { singleDollar: false } },
    tags: { ...tags },
    components: { p, li, td },
  }));
  let text = 'One\n\n- a\n- b\n\n| a |\n| - |\n| 1 |\n\n';
  await markdown.update(text);
  expect(drawn.toSorted()).toEqual(['li', 'li', 'p', 'td']);
  drawn.length = 0;
  for (const chunk of ['Two', ' three', ' four']) await markdown.update((text += chunk));
  expect(drawn).toEqual(['p', 'p', 'p']);
  markdown.unmount();
});

test('adds to a text node and keeps it', async () => {
  const markdown = mount();
  await markdown.update('One');
  const node = markdown.element.querySelector('p')?.firstChild;
  await markdown.update('One two');
  expect(markdown.element.querySelector('p')?.firstChild).toBe(node);
  expect(node?.textContent).toBe('One two');
  markdown.unmount();
});

test('keeps the instance of a component while its part grows', async () => {
  let made = 0;
  const codeBlock = defineComponent({
    props: { code: String, language: String, meta: String, done: Boolean },
    setup(props: CodeBlockProps) {
      made++;
      return () => h('code-view', { title: JSON.stringify(props) });
    },
  });
  const markdown = mount(() => ({ components: { codeBlock } }));
  await markdown.update('```js x=1\na');
  await markdown.update('```js x=1\nab\n```\n');
  expect(
    JSON.parse(markdown.element.querySelector('code-view')?.getAttribute('title') ?? ''),
  ).toEqual({ code: 'ab', language: 'js', meta: 'x=1', done: true });
  expect(made).toBe(1);
  markdown.unmount();
});

test('draws formulas, and other elements in place of plain ones', async () => {
  const math = ({ text, display, done }: MathProps) => h('i', [text, display, done].join());
  const a: Component = (
    { href }: { href: string },
    { slots }: { slots: { default?: () => unknown } },
  ) => h('a', { href, target: '_blank' }, [slots.default?.()] as never);
  const markdown = mount(() => ({ options: { math: true }, components: { math, a, h1: 'h2' } }));
  await markdown.update('# A [*b*](/c) \\(x\\)', false);
  expect(inside(markdown.element)).toBe(
    '<h2>A <a href="/c" target="_blank"><em>b</em></a> <i>x,false,true</i></h2>',
  );
  const em = markdown.element.querySelector('em');
  await markdown.update('# A [*b*](/d) \\(x\\)', false);
  expect(markdown.element.querySelector('a')?.getAttribute('href')).toBe('/d');
  expect(markdown.element.querySelector('em')).toBe(em);
  markdown.unmount();
});

test('follows settings that change, also inside a reactive object', async () => {
  const options = reactive({ singleTilde: true });
  const components = shallowRef<Record<string, string>>({});
  const markdown = mount(() => ({ options, components: components.value }));
  await markdown.update('~a~ ![b](/c.png)', false);
  expect(inside(markdown.element)).toBe('<p><del>a</del> b</p>');
  options.singleTilde = false;
  await nextTick();
  expect(inside(markdown.element)).toBe('<p>~a~ b</p>');
  components.value = { img: 'img', p: 'div' };
  await nextTick();
  expect(inside(markdown.element)).toBe('<div>~a~ <img src="/c.png" alt="b"></div>');
  markdown.unmount();
});

test('is not confused by names that every object has', async () => {
  const markdown = mount(() => ({ options: { tags: { constructor: {} } }, tags: {} }));
  await markdown.update('<constructor>a</constructor>', false);
  expect(inside(markdown.element)).toBe('<p>a</p>');
  markdown.unmount();
});

test('gives every text its own ids, or the one from `id`', () => {
  const element = document.createElement('div');
  const props = { text: 'a[^1]\n\n[^1]: b', options: { footnotes: true } };
  const app = createApp({
    render: () => [h(Markdown, props), h(Markdown, props), h(Markdown, { ...props, id: 'x-' })],
  });
  app.mount(element);
  const ids = [...element.querySelectorAll('section li')].map((item) => item.id);
  expect(new Set(ids).size).toBe(3);
  expect(ids[2]).toBe('x-note-1');
  expect([...element.querySelectorAll('sup a')].map((a) => a.getAttribute('href'))).toEqual(
    ids.map((id) => `#${id}`),
  );
  app.unmount();
});

test('draws any part your way, and a finished one once', async () => {
  const asked: string[] = [];
  const part: DrawPart = (part, draw) => {
    if (part.kind === 'text') return part.text === '$A' ? h('mark', 'A') : undefined;
    if (part.kind !== 'element') return undefined;
    asked.push(part.name);
    if (part.name === 'del') return null;
    return part.name === 'blockquote' ? h('aside', draw(part.children)) : undefined;
  };
  const markdown = mount(() => ({ part, tags: { ...tags } }));
  const text = 'a *b* ~~c~~ **$A** <stock>D</stock>\n\n> q *r*';
  await markdown.update(text);
  expect(inside(markdown.element)).toBe(
    '<p>a <em>b</em>  <strong><mark>A</mark></strong> <b data-done="true">D</b></p>' +
      '<aside><p>q <em>r</em></p></aside>',
  );
  const [box, word] = ['aside', 'aside em'].map((name) => markdown.element.querySelector(name));
  asked.length = 0;
  await markdown.update(`${text} s`);
  expect(asked).not.toContain('strong');
  expect(markdown.element.querySelector('aside')).toBe(box);
  expect(markdown.element.querySelector('aside em')).toBe(word);
  expect(box?.textContent).toBe('q r s');
});
