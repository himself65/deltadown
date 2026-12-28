import { Marked } from 'marked';
import { flushSync, hydrate, mount, unmount } from 'svelte';
import { beforeEach, expect, inject, test, vi } from 'vitest';
import { conformance } from '../../deltadown/test/conformance.js';
import { normal } from '../../deltadown/test/html.js';
import { page } from '../../deltadown/test/samples.js';
import { html, Markdown, type MarkdownProps } from '../src/index.js';
import Code from './Code.svelte';
import Formula from './Formula.svelte';
import Link from './Link.svelte';
import Paragraph from './Paragraph.svelte';
import { runs } from './runs.js';
import { part, samples, tags } from './samples.js';

/** Draws with props that can be changed. Every change passes new objects, as an application does. */
function draw(first: MarkdownProps) {
  let props = $state.raw(first);
  const element = document.createElement('div');
  const app = mount(Markdown, {
    target: element,
    props: {
      get text() {
        return props.text;
      },
      get streaming() {
        return props.streaming;
      },
      get options() {
        return props.options && { ...props.options };
      },
      get tags() {
        return props.tags && { ...props.tags };
      },
      get pendingTags() {
        return props.pendingTags;
      },
      get components() {
        return props.components && { ...props.components };
      },
      get part() {
        return props.part;
      },
      get html() {
        return props.html;
      },
      get id() {
        return props.id;
      },
    },
  });
  flushSync();
  return {
    element,
    html: () => clean(element.innerHTML),
    set: (next: Partial<MarkdownProps>) => {
      props = { ...props, ...next };
      flushSync();
    },
    unmount: () => {
      void unmount(app);
    },
  };
}

const clean = (html: string) => html.replace(/<!--[\s\S]*?-->/g, '');

beforeEach(() => {
  runs.length = 0;
});

test.each(
  [undefined, () => undefined].flatMap((part) =>
    conformance((setup) => {
      const { element, set, unmount } = draw({
        text: '',
        part,
        options: setup.options,
        ...(setup.images && { components: { img: 'img' } }),
        ...(setup.html && { html }),
        ...(setup.tags && { tags }),
        pendingTags: setup.pendingTags,
      });
      return {
        element,
        update: (text, streaming) => {
          set({ text, streaming });
        },
        unmount,
      };
    }),
  ),
)('%s', (_, run) => run());

test('adds no spaces', () => {
  const text = 'a **b** *c* `d`\n\n- e\n- [x] f\n\n```\ng\n```';
  expect(draw({ text, streaming: false }).html()).toBe(
    '<p>a <strong>b</strong> <em>c</em> <code>d</code></p><ul class="contains-task-list"><li>e</li>' +
      '<li class="task-list-item"><input type="checkbox" disabled="" checked=""> f</li></ul>' +
      '<pre><code>g\n</code></pre>',
  );
});

test('does not run finished parts again, and keeps their elements', () => {
  const text = 'One *two*.\n\n```js title\na\n```\n\n';
  const { element, set } = draw({ text, components: { p: Paragraph, codeBlock: Code } });
  const before = [...element.querySelectorAll('*')];
  expect(before.map((node) => node.localName)).toEqual(['div', 'em', 'code-view']);
  const first = [['paragraph'], ['code', 'a', 'js', 'title', true]];
  expect(runs).toEqual(first);
  set({ text: `${text}Three` });
  set({ text: `${text}Three **four` });
  const now = [...element.querySelectorAll('*')];
  expect(now.slice(0, 3)).toEqual(before);
  expect(now.slice(0, 3).every((node, i) => node === before[i])).toBe(true);
  expect(element.textContent).toBe('One two.aThree four');
  // The last paragraph runs when it is made and when it changes. The finished parts never do.
  expect(runs).toEqual([...first, ['paragraph'], ['paragraph']]);
  set({ text: `${text}Three **four**\n\n# Five` });
  const count = runs.length;
  set({ text: `${text}Three **four**\n\n# Five six` });
  expect(runs).toHaveLength(count);
});

test('updates a block of code in its place', () => {
  const { element, set } = draw({ text: '```js\na', components: { codeBlock: Code } });
  const block = element.querySelector('code-view');
  set({ text: '```js\nab\n```\n' });
  expect(element.querySelector('code-view')).toBe(block);
  expect(runs).toEqual([
    ['code', 'a', 'js', '', false],
    ['code', 'ab', 'js', '', true],
  ]);
});

test('starts again when a setting has another value', () => {
  const { set, html } = draw({ text: '$$x$$ ![a](/b.png)', streaming: false });
  expect(html()).toBe('<p>$$x$$ a</p>');
  set({ options: { math: true } });
  expect(html()).toBe('<p><code>$$x$$</code> a</p>');
  set({ components: { math: Formula, img: 'img' } });
  expect(html()).toBe(
    '<p><var data-display="false" data-done="true">x</var> <img src="/b.png" alt="a"></p>',
  );
});

test('draws another element or a component in place of one, with what is in it', () => {
  const { element, set, html } = draw({
    text: '# A [*b*](/c)',
    streaming: false,
    components: { h1: 'h2', a: Link },
  });
  expect(html()).toBe('<h2>A <a target="_blank" href="/c"><em>b</em></a></h2>');
  const em = element.querySelector('em');
  set({ text: '# A [*b*](/d)' });
  expect(html()).toBe('<h2>A <a target="_blank" href="/d"><em>b</em></a></h2>');
  expect(element.querySelector('em')).toBe(em);
});

test('reads only names that are there', () => {
  const options = { tags: { constructor: {}, toString: {} } };
  const text = '<constructor>a</constructor> <toString>b</toString>';
  const { html } = draw({ text, streaming: false, options, tags: {}, components: {} });
  expect(html()).toBe('<p>a b</p>');
});

test('gives every component its own ids', () => {
  const props = { text: 'a[^1]\n\n[^1]: b', streaming: false, options: { footnotes: true } };
  const target = document.createElement('div');
  for (const all of [props, props, { ...props, id: 'my-' }])
    mount(Markdown, { target, props: all });
  flushSync();
  const ids = [...target.querySelectorAll('li')].map((note) => note.id);
  expect(new Set(ids).size).toBe(3);
  expect(ids[2]).toBe('my-note-1');
  const links = [...target.querySelectorAll('sup a')].map((link) => link.getAttribute('href'));
  expect(links).toEqual(ids.map((id) => `#${id}`));
});

test('draws on the server what Marked draws', () => {
  expect(normal(clean(inject('pages').page ?? ''))).toBe(
    normal(new Marked().parse(page) as string),
  );
});

test.each(Object.entries(samples))('takes over the page from the server: %s', (name, props) => {
  const warn = vi.spyOn(console, 'warn');
  const error = vi.spyOn(console, 'error');
  const target = document.createElement('div');
  target.innerHTML = inject('pages')[name] ?? '';
  // happy-dom ends a text node at `>`. Browsers do not.
  target.normalize();
  const [shown, before] = [clean(target.innerHTML), [...target.querySelectorAll('*')]];
  const app = hydrate(Markdown, { target, props });
  flushSync();
  expect(warn).not.toHaveBeenCalled();
  expect(error).not.toHaveBeenCalled();
  expect(clean(target.innerHTML)).toBe(shown);
  const now = [...target.querySelectorAll('*')];
  expect(now.length === before.length && now.every((node, i) => node === before[i])).toBe(true);
  // A component that starts in the browser draws the same. Only the ids are others.
  const ids = /[\w-]*note-/g;
  const fresh = draw(props).html();
  expect(normal(fresh.replace(ids, ''))).toBe(normal(shown.replace(ids, '')));
  void unmount(app);
});

test('draws any part your way, and keeps what is in it', () => {
  const text = samples.parts?.text ?? '';
  const view = draw({ text, part, tags });
  expect(view.html()).toBe(
    '<p>a <em>b</em>  <strong><mark>A</mark></strong> <b data-done="true">D</b></p>' +
      '<aside><p>q <em>r</em></p></aside>',
  );
  const [box, word] = ['aside', 'aside em'].map((name) => view.element.querySelector(name));
  view.set({ text: `${text} s` });
  expect(view.element.querySelector('aside')).toBe(box);
  expect(view.element.querySelector('aside em')).toBe(word);
  expect(box?.textContent).toBe('q r s');
  expect(runs).toEqual([['box']]);
});
