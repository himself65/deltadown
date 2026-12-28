import { act, memo, type ReactNode } from 'react';
import { createRoot } from 'react-dom/client';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { cjk, cjkOptions, page } from '../../deltadown/test/samples.js';
import { html, Markdown, type MarkdownProps, type TagProps } from '../src/index.js';
import { system, Text, View } from './native.js';

vi.stubGlobal('IS_REACT_ACT_ENVIRONMENT', true);

const roots: { unmount: () => void }[] = [];

function mount(props: Omit<MarkdownProps, 'children'> = {}) {
  const element = document.createElement('div');
  const root = createRoot(element);
  roots.push(root);
  return {
    element,
    draw: (text: string, more: Partial<MarkdownProps> = {}) => {
      act(() => {
        root.render(
          <Markdown {...props} {...more}>
            {text}
          </Markdown>,
        );
      });
      return element;
    },
  };
}

const once = (text: string, props: Omit<MarkdownProps, 'children'> = {}) =>
  mount({ streaming: false, ...props }).draw(text);

const styleOf = (element: Element | null | undefined) =>
  JSON.parse(element?.getAttribute('data-style') ?? '{}') as Record<string, unknown>;
/** The order of attributes does not count. */
const same = (actual: Element, expected: Element, at: string) => {
  if (!actual.isEqualNode(expected)) expect(actual.innerHTML, at).toBe(expected.innerHTML);
};
/** The innermost text with these words. */
const find = (element: Element, words: string) =>
  [...element.querySelectorAll('rn-text')].findLast((text) => text.textContent.includes(words));
/** The text of each line, one below the other. */
const lines = (element: Element) =>
  [...element.querySelectorAll('rn-text')]
    .filter((text) => !text.parentElement?.closest('rn-text'))
    .map((text) => text.textContent);

/** React Native throws for text outside of `Text`, and a block inside of it has no place. */
function check(element: Element, at: string) {
  const walk = document.createTreeWalker(element, NodeFilter.SHOW_TEXT);
  while (walk.nextNode())
    expect(walk.currentNode.parentElement?.closest('rn-text'), `${at}: text outside`).toBeTruthy();
  expect(element.querySelector('rn-text rn-view, rn-text rn-scroll'), `${at}: block in text`).toBe(
    null,
  );
}

beforeEach(() => {
  system.scheme = 'light';
  system.opened = [];
});
afterEach(() => {
  act(() => {
    for (const root of roots.splice(0)) root.unmount();
  });
});

const mixed = `${page}

<details open><summary>More</summary>

A <kbd>K</kbd> and <u>line</u> H<sub>2</sub>O

- in <b>HTML</b>
</details>

<table><tr><td colspan="2">wide</td></tr><tr><td><p>a</p><ul><li>b</li></ul></td><td>c</td></tr></table>

<pre>
x
  y</pre>

1. loose

   \`\`\`js
   let a;
   \`\`\`

2. [ ] task

Note[^1] and \\(x\\).

$$
y
$$

[^1]: The *note*.
`;

test.each<[string, string, Omit<MarkdownProps, 'children'>]>([
  ['the page', page, {}],
  ['Chinese text', cjk, { options: cjkOptions }],
  ['HTML, notes and formulas', mixed, { html, options: { footnotes: true, math: true } }],
])('draws every prefix of %s like a new component would', (_, text, props) => {
  const stream = mount(props);
  for (let end = 1; end <= text.length + 2; end += 3) {
    const part = text.slice(0, end);
    for (const streaming of [false, true]) {
      stream.draw(part, { streaming });
      const at = JSON.stringify(part.slice(-30));
      check(stream.element, at);
      same(stream.element, once(part, { ...props, streaming }), at);
    }
  }
});

test('draws blocks one below the other', () => {
  const text =
    '# Title\n\nOne\ntwo  \nthree\n\n- a **b**\n  - c\n\n> q\n\n```js\nlet a;\n\nb\n```\n\n3. x\n4. y';
  expect(lines(once(text))).toEqual([
    'Title',
    'One two\nthree',
    '•',
    'a b',
    '•',
    'c',
    'q',
    'let a;\n\nb',
    '3.',
    'x',
    '4.',
    'y',
  ]);
});

test('says what a heading, a link and a task are', () => {
  const drawn = once('## Two\n\n[a](https://example.com)\n\n- [x] done\n- [ ] open\n\n  more');
  expect(drawn.querySelector('[role=header]')?.textContent).toBe('Two');
  expect(drawn.querySelector('[role=link]')?.textContent).toBe('a');
  const boxes = [...drawn.querySelectorAll('[role=checkbox]')];
  expect(boxes.map((box) => box.getAttribute('aria-checked'))).toEqual(['true', 'false']);
  expect(lines(drawn)).toEqual(['Two', 'a', '✓', 'done', 'open', 'more']);
});

test('opens links', () => {
  const press = (element: Element) => {
    act(() => {
      element.querySelector<HTMLElement>('[role=link]')?.click();
    });
  };
  press(once('[a](https://example.com/?a=1&amp;b=2)'));
  expect(system.opened).toEqual(['https://example.com/?a=1&b=2']);
  // The system cannot open these.
  expect(once('[a](/docs)').querySelector('[role=link]')).toBe(null);

  const onLinkPress = vi.fn();
  press(once('[a](/docs)', { onLinkPress }));
  expect(onLinkPress).toHaveBeenCalledExactlyOnceWith('/docs');
  expect(system.opened).toHaveLength(1);
});

test('uses the newest onLinkPress without drawing again', () => {
  const [before, after] = [vi.fn(), vi.fn()];
  const stream = mount();
  stream.draw('[a](b)', { onLinkPress: before });
  stream.draw('[a](b)', { onLinkPress: after });
  act(() => {
    stream.element.querySelector<HTMLElement>('[role=link]')?.click();
  });
  expect(before).not.toHaveBeenCalled();
  expect(after).toHaveBeenCalledOnce();
});

test.each([
  ['[a](javascript:alert(1))', 'a'],
  ['[a](data:text/html,x)', 'a'],
  ['![a *b*](https://example.com/c.png)', 'a b'],
  ['a <img src=x onerror=alert(1)>', 'a <img src=x onerror=alert(1)>'],
  ['a<br/>b', 'a\nb'],
])('is safe with %s', (text, expected) => {
  const drawn = once(text, { onLinkPress: vi.fn() });
  expect(drawn.textContent).toBe(expected);
  expect(drawn.querySelector('[role=link]')).toBe(null);
});

const Stock = ({ text, done }: TagProps) => <Text>{`${text}${done ? '' : '…'}`}</Text>;
const Card = ({ text, attributes }: TagProps) => (
  <View>
    <Text>{`${attributes.day ?? ''} ${text}`}</Text>
  </View>
);

test('draws tags, and gives a card the whole width', () => {
  const props = {
    options: { tags: { card: { attributes: ['day'] } } },
    tags: { stock: Stock, card: Card },
  };
  const stream = mount(props);
  expect(stream.draw('Buy <sto').textContent).toBe('Buy ');
  expect(stream.draw('Buy <stock>AA').textContent).toBe('Buy AA…');
  expect(stream.draw('Buy <stock>A&amp;B</stock>.').textContent).toBe('Buy A&B.');
  const card = stream.draw('Hi\n\n<card day="Sat">22°</card>\n\nBye');
  expect(card.textContent).toBe('HiSat 22°Bye');
  check(card, 'card');
  expect(once('<stock>AAPL</stock>', { options: { tags: { stock: {} } } }).textContent).toBe(
    'AAPL',
  );
});

test('draws your components', () => {
  const Code = memo(function Code({
    code,
    language,
    done,
  }: {
    code: string;
    language: string;
    done: boolean;
  }) {
    return <Text>{`${language}|${code}|${String(done)}`}</Text>;
  });
  const components = {
    codeBlock: Code,
    math: ({ text, display }: { text: string; display: boolean }) => (
      <Text>{`${text}|${String(display)}`}</Text>
    ),
    img: ({ src, alt }: { src: string; alt: string }) => <Text>{`${src}|${alt}`}</Text>,
  };
  const text = '```ts\nlet a;\n```\n\n$$\nx\n$$\n\n![b](https://example.com/c.png)';
  expect(lines(once(text, { components, options: { math: true } }))).toEqual([
    'ts|let a;|true',
    'x|true',
    'https://example.com/c.png|b',
  ]);
});

test('raises the numbers of notes', () => {
  const options = { footnotes: true };
  const drawn = once('One[^1].\n\n[^1]: Note.', { options, onLinkPress: vi.fn() });
  expect(lines(drawn)).toEqual(['One¹.', '1.', 'Note.']);
  expect(drawn.querySelector('[role=link]')).toBe(null);
});

test('aligns the cells of a table', () => {
  const drawn = once('| a | b |\n| --- | ---: |\n| 1 | **2** |');
  expect(styleOf(find(drawn, 'a'))).toMatchObject({ fontWeight: '600' });
  const cell = find(drawn, '2')?.parentElement;
  expect(styleOf(cell)).toMatchObject({ textAlign: 'right' });
  expect(styleOf(cell?.parentElement)).toMatchObject({ width: 120, flexGrow: 1 });
  const wide = once('<table><tr><td colspan="2">w</td></tr></table>', { html });
  expect(styleOf(find(wide, 'w')?.parentElement)).toMatchObject({ width: 240, flexGrow: 2 });
});

test('adds your styles, and follows the colors of the system', () => {
  const styles = { text: { fontSize: 20 }, strong: { color: 'red' } };
  const light = once('a **b**', { styles });
  expect(styleOf(find(light, 'a'))).toMatchObject({
    fontSize: 20,
    lineHeight: 24,
    color: '#18181b',
  });
  expect(styleOf(find(light, 'b'))).toEqual({ fontWeight: '700', color: 'red' });
  system.scheme = 'dark';
  expect(styleOf(find(once('a'), 'a')).color).toBe('#f4f4f5');
  expect(styleOf(find(once('a', { colorScheme: 'light' }), 'a')).color).toBe('#18181b');
  expect(find(once('a', { selectable: true }), 'a')?.getAttribute('data-selectable')).toBe('true');
});

test('draws only what changed, also with props that are written in place', () => {
  const drawn: string[] = [];
  const Seen = ({ text }: TagProps): ReactNode => {
    drawn.push(text);
    return text;
  };
  const stream = mount();
  let text =
    'x <seen>one</seen>\n\n- y <seen>two</seen>\n- z\n\n| a |\n| - |\n| b <seen>three</seen> |\n';
  const draw = () =>
    stream.draw(text, {
      options: {},
      tags: { seen: Seen },
      styles: { text: { fontSize: 17 } },
      components: {},
      onLinkPress: () => undefined,
    });
  draw();
  const before = [...stream.element.querySelectorAll('rn-text')];
  expect(drawn).toEqual(['one', 'two', 'three']);
  for (const chunk of ['| c', ' |\n', '\nThe', ' end', ' of **it', '**']) {
    text += chunk;
    draw();
  }
  expect(drawn).toHaveLength(3);
  const now = new Set(stream.element.querySelectorAll('rn-text'));
  expect(before.every((element) => now.has(element))).toBe(true);
  expect(styleOf(find(stream.element, 'it'))).toEqual({ fontWeight: '700' });
});

test('follows text that is replaced', () => {
  const stream = mount();
  for (const text of ['# One\n\ntwo', '# One\n\n2', '', 'Three', '- a', '# One\n\ntwo']) {
    stream.draw(text);
    same(stream.element, once(text, { streaming: true }), text);
  }
});
