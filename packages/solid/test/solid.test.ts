import { render } from '@solidjs/web';
import {
  type Component,
  createComponent,
  createEffect,
  createMemo,
  createSignal,
  type Element as Drawn,
  flush,
  onSettled,
} from 'solid-js';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { conformance } from '../../deltadown/test/conformance.js';
import {
  type CodeBlockProps,
  type DrawPart,
  html,
  Markdown,
  type MarkdownProps,
  type PartProps,
  type TagProps,
} from '../src/index.js';
import { element } from './element.js';

// Solid reports wrong uses of its API on the console.
beforeEach(() => {
  vi.spyOn(console, 'warn');
  vi.spyOn(console, 'error');
});
afterEach(() => {
  expect(console.warn).not.toHaveBeenCalled();
  expect(console.error).not.toHaveBeenCalled();
  vi.restoreAllMocks();
});

type Settings = Omit<MarkdownProps, 'text' | 'streaming'>;

/** `settings` runs again with every update, as an object that is written in place would. */
function mount(settings: () => Settings = () => ({})) {
  const root = document.createElement('div');
  const [state, setState] = createSignal({ text: '', streaming: true });
  const unmount = render(
    () =>
      createComponent(Markdown, {
        get text() {
          return state().text;
        },
        get streaming() {
          return state().streaming;
        },
        get options() {
          state();
          return settings().options;
        },
        get tags() {
          return settings().tags;
        },
        get pendingTags() {
          return settings().pendingTags;
        },
        get components() {
          state();
          return settings().components;
        },
        get part() {
          return settings().part;
        },
        get html() {
          return settings().html;
        },
        get id() {
          return settings().id;
        },
      }),
    root,
  );
  const update = (text: string, streaming = true) => {
    setState({ text, streaming });
    flush();
  };
  return { element: root, update, unmount };
}

const tags: Record<string, Component<TagProps>> = {
  stock: (props) =>
    element('b', {
      get 'data-done'() {
        return String(props.done);
      },
      get children() {
        return props.text;
      },
    }),
  reference: (props) =>
    element('cite', {
      get title() {
        return props.attributes.url;
      },
      get children() {
        return props.text;
      },
    }),
};

test.each(
  [undefined, () => undefined].flatMap((part) =>
    conformance((setup) =>
      mount(() => ({
        part,
        options: setup.options,
        components: setup.images ? { img: 'img' } : {},
        ...(setup.html && { html }),
        ...(setup.tags && { tags }),
        pendingTags: setup.pendingTags,
      })),
    ),
  ),
)('%s', (_, run) => run());

test('streams by default, and shows open marks as they are at the end', () => {
  const root = document.createElement('div');
  render(() => createComponent(Markdown, { text: 'a **bold' }), root);
  expect(root.innerHTML).toBe('<p>a <strong>bold</strong></p>');
  const markdown = mount();
  markdown.update('a **bold');
  markdown.update('a **bold', false);
  expect(markdown.element.innerHTML).toBe('<p>a **bold</p>');
});

test('keeps a text node when its text grows', () => {
  const markdown = mount();
  markdown.update('One');
  const node = markdown.element.firstChild?.firstChild;
  markdown.update('One two');
  markdown.update('One two **three**');
  expect(markdown.element.firstChild?.firstChild).toBe(node);
  expect(node?.textContent).toBe('One two ');
});

test('makes a component once and changes its props', () => {
  let made = 0;
  let gone = 0;
  const seen: [string, string, string, boolean][] = [];
  const languages: string[] = [];
  const codeBlock = (props: CodeBlockProps): Drawn => {
    made++;
    onSettled(() => () => {
      gone++;
    });
    createEffect(
      () =>
        [props.code, props.language, props.meta, props.done] as [string, string, string, boolean],
      (now) => {
        seen.push(now);
      },
    );
    const language = createMemo(() => props.language);
    createEffect(language, (now) => {
      languages.push(now);
    });
    return element('code-view', {
      get children() {
        return props.code;
      },
    });
  };
  const markdown = mount(() => ({ components: { codeBlock } }));
  markdown.update('```js x\na');
  const block = markdown.element.firstChild;
  markdown.update('```js x\nab\n```\n');
  markdown.update('```js x\nab\n```\n\nText');
  expect(markdown.element.firstChild).toBe(block);
  expect(block?.textContent).toBe('ab');
  expect([made, gone]).toEqual([1, 0]);
  expect(languages).toEqual(['js']);
  expect(seen).toEqual([
    ['a', 'js', 'x', false],
    ['ab', 'js', 'x', true],
  ]);
  markdown.update('Text');
  expect([made, gone]).toEqual([1, 1]);
});

test('does not run finished parts again', () => {
  let made = 0;
  let read = 0;
  const count = (name: string) => (props: { children: Drawn }) => {
    made++;
    return element(name, {
      get title() {
        read++;
        return 'x';
      },
      get children() {
        read++;
        return props.children;
      },
    });
  };
  const components = { p: count('p'), li: count('li'), em: count('em') };
  const markdown = mount(() => ({ components: { ...components } }));
  let text = 'One *a*.\n\n- b\n- *c*\n\n# End';
  markdown.update(text);
  const before = [made, read];
  expect(made).toBe(5);
  for (const chunk of [' of', ' the', ' text', '\n\n## And', ' more']) {
    text += chunk;
    markdown.update(text);
  }
  expect(markdown.element.lastChild?.textContent).toBe('And more');
  expect([made, read]).toEqual(before);
});

test('touches only what changed on the page', async () => {
  const markdown = mount();
  markdown.update('One.\n\n- a\n- b\n\nTwo');
  const changes: MutationRecord[] = [];
  const observer = new MutationObserver((records) => changes.push(...records));
  observer.observe(markdown.element, {
    subtree: true,
    childList: true,
    characterData: true,
    attributes: true,
  });
  markdown.update('One.\n\n- a\n- b\n\nTwo three');
  await new Promise((resolve) => setTimeout(resolve, 10));
  changes.push(...observer.takeRecords());
  expect(changes.map(({ type, target }) => [type, target.textContent])).toEqual([
    ['characterData', 'Two three'],
  ]);
});

test('a component never sees the props of another part', () => {
  const codeBlock = (props: CodeBlockProps): Drawn => {
    const lines = createMemo(() => props.code.split('\n').length);
    return element('code-view', {
      get children() {
        return `${String(lines())} ${props.language.toUpperCase()}`;
      },
    });
  };
  const stock = (props: TagProps): Drawn => {
    const count = createMemo(() => Object.keys(props.attributes).length + props.name.length);
    return element('b', {
      get children() {
        return String(count());
      },
    });
  };
  const markdown = mount(() => ({ components: { codeBlock }, tags: { stock } }));
  for (const [text, expected] of [
    ['```js\na\nb', '<code-view>2 JS</code-view>'],
    ['Text', '<p>Text</p>'],
    ['```\na', '<code-view>1 </code-view>'],
    ['- a', '<ul><li>a</li></ul>'],
    ['<stock>a</stock>', '<p><b>5</b></p>'],
    ['a', '<p>a</p>'],
    ['<stock>a</stock>', '<p><b>5</b></p>'],
    ['*a*', '<p><em>a</em></p>'],
  ] as const) {
    markdown.update(text);
    expect(markdown.element.innerHTML).toBe(expected);
  }
});

test('draws another element in place of one, with what is in it', () => {
  const a = (props: { href: string; children: Drawn }): Drawn =>
    element('a', {
      get href() {
        return props.href;
      },
      target: '_blank',
      get children() {
        return props.children;
      },
    });
  const markdown = mount(() => ({ components: { h1: 'h2', a } }));
  markdown.update('# A [*b*](/c)', false);
  expect(markdown.element.innerHTML).toBe('<h2>A <a href="/c" target="_blank"><em>b</em></a></h2>');
  const link = markdown.element.querySelector('a');
  markdown.update('# A [*b*](/d)', false);
  expect(markdown.element.innerHTML).toBe('<h2>A <a href="/d" target="_blank"><em>b</em></a></h2>');
  expect(markdown.element.querySelector('a')).toBe(link);
});

test('tells a tag from an element with the same component', () => {
  const both = (props: { text?: string; children?: Drawn }): Drawn =>
    element('i', {
      get children() {
        return props.text ?? props.children;
      },
    });
  const markdown = mount(() => ({ components: { em: both }, tags: { x: both } }));
  markdown.update('<x>a</x>');
  markdown.update('*b*');
  expect(markdown.element.innerHTML).toBe('<p><i>b</i></p>');
  markdown.update('<x>a</x>');
  expect(markdown.element.innerHTML).toBe('<p><i>a</i></p>');
});

test('draws formulas with a component', () => {
  const math = (props: { text: string; display: boolean; done: boolean }): Drawn =>
    element('i', {
      get title() {
        return JSON.stringify([props.display, props.done]);
      },
      get children() {
        return props.text;
      },
    });
  const markdown = mount(() => ({ options: { math: true }, components: { math } }));
  markdown.update('$$\nx');
  const formula = markdown.element.querySelector('i');
  expect(formula?.title).toBe('[true,false]');
  markdown.update('$$\nx^2\n$$\n');
  expect(markdown.element.querySelector('i')).toBe(formula);
  expect([formula?.title, formula?.textContent]).toEqual(['[true,true]', 'x^2']);
});

test('reads only own names', () => {
  const markdown = mount(() => ({
    options: { tags: { constructor: {}, toString: {} } },
    tags: {},
    components: {},
  }));
  markdown.update('<constructor>a</constructor> <toString>b</toString>', false);
  expect(markdown.element.innerHTML).toBe('<p>a b</p>');
});

test('follows other settings', () => {
  const [settings, setSettings] = createSignal<Settings>({});
  const markdown = mount(settings);
  markdown.update('$a$ <x>b</x> ![c](/c.png)', false);
  const first = markdown.element.innerHTML;
  setSettings({
    options: { math: true },
    tags: {
      x: (props) =>
        element('u', {
          title: 'x',
          get children() {
            return props.text;
          },
        }),
    },
    components: { img: 'img', math: () => 'M' },
  });
  flush();
  expect(markdown.element.innerHTML).not.toBe(first);
  expect(markdown.element.querySelector('u')?.textContent).toBe('b');
  expect(markdown.element.querySelector('img')?.getAttribute('src')).toBe('/c.png');
  setSettings({});
  flush();
  expect(markdown.element.innerHTML).toBe(first);
});

test('gives two texts other ids for their footnotes', () => {
  const settings = (): Settings => ({ options: { footnotes: true } });
  const ids = [mount(settings), mount(settings), mount(() => ({ ...settings(), id: 'x-' }))].map(
    (markdown) => {
      markdown.update('One[^1].\n\n[^1]: Note.', false);
      const id = markdown.element.querySelector('li')?.id ?? '';
      expect(markdown.element.querySelector('a')?.getAttribute('href')).toBe(`#${id}`);
      return id;
    },
  );
  expect(new Set(ids).size).toBe(3);
  expect(ids[2]).toBe('x-note-1');
});

test('draws any part your way, and keeps what is in it', () => {
  let made = 0;
  const Box: Component<PartProps> = (props) => {
    made++;
    return element('aside', {
      get children() {
        return createComponent(props.draw, {
          get parts() {
            return props.part.kind === 'text' ? [] : props.part.children;
          },
        });
      },
    });
  };
  const Chip: Component<PartProps> = () => element('mark', { children: 'A' });
  const part: DrawPart = (part) => {
    if (part.kind === 'text') return part.text === '$A' ? Chip : undefined;
    if (part.kind !== 'element') return undefined;
    if (part.name === 'del') return null;
    return part.name === 'blockquote' ? Box : undefined;
  };
  const markdown = mount(() => ({ part, tags }));
  const text = 'a *b* ~~c~~ **$A** <stock>D</stock>\n\n> q *r*';
  markdown.update(text);
  expect(markdown.element.innerHTML).toBe(
    '<p>a <em>b</em>  <strong><mark>A</mark></strong> <b data-done="true">D</b></p>' +
      '<aside><p>q <em>r</em></p></aside>',
  );
  const [box, word] = ['aside', 'aside em'].map((name) => markdown.element.querySelector(name));
  markdown.update(`${text} s`);
  expect(markdown.element.querySelector('aside')).toBe(box);
  expect(markdown.element.querySelector('aside em')).toBe(word);
  expect(box?.textContent).toBe('q r s');
  expect(made).toBe(1);
});
