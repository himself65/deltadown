import { type ApplicationRef, createComponent, type Type } from '@angular/core';
import { createApplication } from '@angular/platform-browser';
import { type DrawPart, html, Markdown } from '@deltadown/angular';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { conformance } from '../../deltadown/test/conformance.js';
import {
  App,
  Box,
  Chip,
  CodeView,
  FoldBox,
  IfBox,
  Live,
  log,
  MathView,
  opened,
  Plain,
  Reference,
  ShadowBox,
  Stock,
  TagView,
} from './components.js';

let app: ApplicationRef;

beforeEach(async () => {
  log.length = 0;
  vi.spyOn(console, 'error');
  vi.spyOn(console, 'warn');
  app = await createApplication();
});

afterEach(() => {
  app.destroy();
  expect(console.error).not.toHaveBeenCalled();
  expect(console.warn).not.toHaveBeenCalled();
  vi.restoreAllMocks();
});

function mount<T>(type: Type<T>, inputs: Record<string, unknown> = {}) {
  const ref = createComponent(type, { environmentInjector: app.injector });
  const set = (values: Record<string, unknown>) => {
    for (const [name, value] of Object.entries(values)) ref.setInput(name, value);
  };
  set(inputs);
  app.attachView(ref.hostView);
  return {
    ref,
    element: ref.location.nativeElement as HTMLElement,
    update: async (text: string, streaming = true) => {
      set({ text, streaming });
      await app.whenStable();
    },
  };
}

test.each(
  [undefined, () => undefined].flatMap((part) =>
    conformance((setup) => {
      const { ref, element } = mount(Markdown, {
        text: '',
        part,
        options: setup.options,
        ...(setup.images && { components: { img: 'img' } }),
        ...(setup.html && { html }),
        ...(setup.tags && { tags: { stock: Stock, reference: Reference } }),
        ...(setup.pendingTags && { pendingTags: true }),
      });
      return {
        element,
        update: (text, streaming) => {
          ref.setInput('text', text);
          ref.setInput('streaming', streaming);
          app.tick();
        },
        unmount: () => {
          ref.destroy();
        },
      };
    }),
  ),
)('%s', (_, run) => run());

test('gives components their inputs, without a call for change detection', async () => {
  const { element, update } = mount(Markdown, {
    options: { math: true },
    components: { codeBlock: CodeView, math: MathView, h1: 'h2' },
  });
  await update('# A\n\n```js title\na');
  const block = element.querySelector('code-view');
  expect(element.innerHTML).toBe('<h2>A</h2><code-view>js|title|a|false</code-view>');
  await update('# A\n\n```js title\nab\n```\n\n$$\nx\n$$\n', false);
  expect(element.innerHTML).toBe(
    '<h2>A</h2><code-view>js|title|ab|true</code-view><math-view>x|true|true</math-view>',
  );
  expect(element.querySelector('code-view')).toBe(block);
});

test('sets only the inputs that changed, and none in a finished part', async () => {
  const { update } = mount(Markdown, {
    options: { tags: { note: { attributes: ['a'] } } },
    tags: { note: TagView },
    components: { codeBlock: CodeView },
  });
  let text = '```js\na';
  await update(text);
  await update((text += 'b'));
  await update((text += '\n```\n'));
  expect(log).toEqual(['code,done,language,meta', 'code', 'done']);
  log.length = 0;
  for (const chunk of ['\nText', ' and', ' **more', '**\n\n- a', '\n- b\n\n']) {
    await update((text += chunk));
  }
  expect(log).toEqual([]);
  await update((text += '<note a="1">x'));
  await update((text += 'y'));
  await update(`${text}</note> z`);
  expect(log).toEqual(['attributes,name,text', 'text']);
});

test('destroys components that leave the page, and all of them at the end', async () => {
  const { ref, update } = mount(Markdown, {
    tags: { stock: Stock },
    components: { codeBlock: CodeView },
  });
  await update('- <stock>A</stock>\n- <stock>B</stock>\n\n```\na\n```\n', false);
  expect(app.viewCount).toBe(4);
  await update('- <stock>A</stock>', false);
  expect(app.viewCount).toBe(2);
  expect(log).toEqual(['code,done,language,meta', 'destroyed']);
  await update('```\na\n```\n\n<stock>A</stock>', false);
  expect(app.viewCount).toBe(3);
  ref.setInput('components', {});
  await app.whenStable();
  expect(app.viewCount).toBe(2);
  ref.destroy();
  expect(app.viewCount).toBe(0);
  expect(log.filter((entry) => entry === 'destroyed')).toHaveLength(2);
});

test('draws again only if the settings have other values', async () => {
  const { ref, element } = mount(App);
  await app.whenStable();
  const [heading, code] = [element.querySelector('h2'), element.querySelector('code-view')];
  expect(heading?.textContent).toBe('Hi');
  ref.instance.other.set(1);
  ref.instance.text.update((text) => `${text}\n- more`);
  await app.whenStable();
  expect(element.textContent).toContain('more');
  expect(element.querySelector('h2')).toBe(heading);
  expect(element.querySelector('code-view')).toBe(code);
  ref.instance.footnotes.set(true);
  await app.whenStable();
  expect(element.querySelector('h2')).not.toBe(heading);
  expect(app.viewCount).toBe(5);
});

test('a component can inject from around the text, and updates itself', async () => {
  const { ref, element } = mount(App);
  await app.whenStable();
  expect(element.querySelector('plain-view')?.textContent).toBe('Hello');
  ref.instance.greeting.text.set('Bye');
  await app.whenStable();
  expect(element.querySelector('plain-view')?.textContent).toBe('Bye');
});

test('a component in place of a plain element is left out', async () => {
  const { element, update } = mount(Markdown, { components: { p: Plain } });
  await update('a');
  expect(element.innerHTML).toBe('<p>a</p>');
});

test('draws any part your way, keeps what is in it, and destroys it at the end', async () => {
  const part: DrawPart = (part) => {
    if (part.kind === 'text') return part.text === '$A' ? Chip : undefined;
    if (part.kind !== 'element') return undefined;
    if (part.name === 'del') return null;
    return part.name === 'blockquote' ? Box : undefined;
  };
  const { ref, element, update } = mount(Markdown, { part, tags: { stock: Stock } });
  const text = 'a *b* ~~c~~ **$A** d\n\n> q *r* <stock>D</stock>';
  await update(text);
  expect(element.innerHTML).toBe(
    '<p>a <em>b</em>  <strong><mark>text</mark></strong> d</p>' +
      '<aside><deltadown-parts ngskiphydration="true"><p>q <em>r</em> <b data-done="true">D</b></p>' +
      '</deltadown-parts></aside>',
  );
  expect(app.viewCount).toBe(4);
  const [box, word] = ['aside', 'aside em'].map((name) => element.querySelector(name));
  await update(`${text} s`);
  expect(element.querySelector('aside')).toBe(box);
  expect(element.querySelector('aside em')).toBe(word);
  expect(box?.textContent).toBe('q r D s');
  await update('> q', false);
  expect(app.viewCount).toBe(2);
  expect(log).toEqual(['box destroyed']);
  ref.destroy();
  expect(app.viewCount).toBe(0);
});

const quotes =
  (type: Type<unknown>): DrawPart =>
  (part) =>
    part.kind === 'element' && part.name === 'blockquote' ? type : undefined;

test('draws all of your parts at once, however deep', async () => {
  const { element, update } = mount(Markdown, { part: quotes(Box) });
  await update(`${'>'.repeat(60)} deep`);
  expect(element.querySelectorAll('aside')).toHaveLength(60);
  expect(element.textContent).toBe('deep');
  await update(`${'>'.repeat(60)} deeper`);
  expect(element.textContent).toBe('deeper');
});

test.each([ShadowBox, FoldBox, IfBox])('keeps what is in %o, until it is gone', async (type) => {
  opened.set(false);
  const { ref, element, update } = mount(Markdown, { part: quotes(type), tags: { live: Live } });
  await update('> q <live>D</live>');
  opened.set(true);
  await app.whenStable();
  const box = element.firstElementChild;
  expect((box?.shadowRoot ?? box)?.querySelector('live-tag')?.textContent).toBe('D');
  expect(app.viewCount).toBe(3);
  expect(log).toEqual([]);
  opened.set(false);
  await app.whenStable();
  expect(log).toEqual(type === IfBox ? ['live destroyed'] : []);
  await update('q');
  expect(log).toEqual(['live destroyed']);
  expect(app.viewCount).toBe(1);
  ref.destroy();
  expect(app.viewCount).toBe(0);
});

test('draws what your function left out before', async () => {
  const part: DrawPart = (part) => (part.kind === 'code' && !part.props.done ? null : undefined);
  const { element, update } = mount(Markdown, { part, components: { codeBlock: CodeView } });
  await update('```js\na');
  expect(element.innerHTML).toBe('');
  await update('```js\na\n```');
  expect(element.textContent).toBe('js||a|true');
});
