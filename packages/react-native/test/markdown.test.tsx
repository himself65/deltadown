/* oxlint-disable @eslint-react/no-array-index-key -- Nothing moves in these lists. */
import { act, Children, isValidElement, memo, type ReactNode } from 'react';
import { createRoot } from 'react-dom/client';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { cjk, cjkOptions, page } from '../../deltadown/test/samples.js';
import {
  type DrawPart,
  html,
  type LinkProps,
  Markdown,
  type MarkdownProps,
  type Part,
  type TableProps,
  type TagProps,
  type TextLine,
  type TextProps,
} from '../src/index.js';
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

/** Parts of a text without the text around them. */
function drawAlone(children: readonly ReactNode[]) {
  const container = document.createElement('div');
  const root = createRoot(container);
  roots.push(root);
  act(() => {
    root.render(children);
  });
  return { container };
}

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

/** Like a native text that finds only the strings that it gets itself. */
function Strict({ children, nested, ...props }: TextProps): ReactNode {
  // oxlint-disable-next-line @eslint-react/no-children-to-array -- As such a component does it.
  const words = Children.toArray(children).map((child, i) =>
    isValidElement(child) ? child : <span key={i}>{child}</span>,
  );
  return <Text {...props}>{nested ? words : [<i key="top" />, ...words]}</Text>;
}

/** Every word is in a string that `Strict` has seen, and every text knows whether it is nested. */
function checkStrict(element: Element, at: string) {
  const walk = document.createTreeWalker(element, NodeFilter.SHOW_TEXT);
  while (walk.nextNode())
    expect(walk.currentNode.parentElement?.tagName, `${at}: lost words`).toBe('SPAN');
  for (const text of element.querySelectorAll('rn-text'))
    expect(text.firstElementChild?.tagName === 'I', at).toBe(
      !text.parentElement?.closest('rn-text'),
    );
}

test.each<[string, string, Omit<MarkdownProps, 'children'>]>([
  ['the page', page, {}],
  ['Chinese text', cjk, { options: cjkOptions }],
  ['HTML, notes and formulas', mixed, { html, options: { footnotes: true, math: true } }],
  ['the page in joined text', page, { joinText: true, components: { text: Strict } }],
  [
    'HTML, notes and formulas in joined text',
    mixed,
    {
      html,
      joinText: true,
      components: { text: Strict },
      options: { footnotes: true, math: true },
    },
  ],
])('draws every prefix of %s like a new component would', (_, text, props) => {
  const stream = mount(props);
  for (let end = 1; end <= text.length + 2; end += 3) {
    const part = text.slice(0, end);
    for (const streaming of [false, true]) {
      stream.draw(part, { streaming });
      const at = JSON.stringify(part.slice(-30));
      check(stream.element, at);
      if (props.components?.text) checkStrict(stream.element, at);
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

test('draws a card that is still arriving if you want it', () => {
  const seen: object[] = [];
  const card = (props: TagProps) => {
    seen.push(props);
    return <Card {...props} />;
  };
  const props = { options: { tags: { card: { attributes: ['day'] } } }, tags: { card } };
  const text = 'Hi\n\n<card day="Sat" from="https://exa';
  expect(once(text, props).textContent).toBe('Hi');
  expect(seen).toEqual([]);
  check(once(text, { ...props, streaming: true, pendingTags: true }), 'card');
  const attributes = { day: 'Sat' };
  expect(seen).toEqual([{ name: 'card', text: '', attributes, done: false, pending: true }]);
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
  const even = once('<table><tr><td align="justify">w</td></tr></table>', { html });
  expect(styleOf(find(even, 'w'))).toMatchObject({ textAlign: 'justify' });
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
  // A marker is drawn like the words next to it.
  const item = once('1. a', { selectable: true });
  expect(find(item, '1.')?.getAttribute('data-selectable')).toBe('true');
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

test('joins text, so that a selection can go across blocks', () => {
  const text =
    '# Title\n\nOne **b**\n\n3. x\n\n   more\n   - y\n4. z\n\n- [x] done\n- [ ] open\n\n> q\n\nA\n\nB';
  const drawn = once(text, { joinText: true, selectable: true });
  expect(lines(drawn)).toEqual([
    'Title\n\nOne b\n\n3. x\n\n   more\n\n   • y\n\n4. z\n\n☑ done\n\n☐ open',
    'q',
    'A\n\nB',
  ]);
  expect(drawn.querySelectorAll('[data-selectable]')).toHaveLength(3);
  expect(drawn.querySelector('[role=header]')?.textContent).toBe('Title');
  expect(styleOf(find(drawn, 'Title'))).toMatchObject({ fontSize: 24 });
});

test('tells your text where its lines are', () => {
  const seen: { lines: readonly TextLine[]; element: Element }[] = [];
  const Lines = ({ lines, ...props }: TextProps): ReactNode => (
    <span
      ref={(element) => {
        if (element && lines) seen.push({ lines, element });
      }}
    >
      <Text {...props} />
    </span>
  );
  const part: DrawPart = (part) =>
    part.kind === 'element' && part.name === 'strong' ? <Text>drawn</Text> : undefined;
  const props = { joinText: true, components: { text: Lines }, part };
  const stream = mount(props);
  const text = '# A\n\nb **c**\n\n3. d\n\n   e\n   - [x] f\n4. g\n\n> - h\n> - i';
  const shape = (lines: readonly TextLine[]) =>
    lines.map(({ breaks, space, prefix, heading }) => [breaks, space, prefix, heading]);
  for (let end = 1; end <= text.length; end++) {
    seen.length = 0;
    stream.draw(text.slice(0, end));
    for (const { lines, element } of seen) {
      const words = lines.map((line) => {
        const { container } = drawAlone(line.children);
        return line.breaks + line.prefix + container.textContent;
      });
      expect(words.join(''), text.slice(0, end)).toBe(element.textContent);
    }
  }
  seen.length = 0;
  once(text, props);
  expect(seen.map(({ lines }) => shape(lines))).toEqual([
    [
      ['', 0, '', 'h1'],
      ['\n\n', 12, '', undefined],
      ['\n\n', 12, '3. ', undefined],
      ['\n\n', 6, '   ', undefined],
      ['\n\n', 6, '   ☑ ', undefined],
      ['\n\n', 6, '4. ', undefined],
    ],
    [
      ['', 0, '• ', undefined],
      ['\n\n', 6, '• ', undefined],
    ],
  ]);
});

test('keeps the lines that did not change', () => {
  const seen: (readonly TextLine[])[] = [];
  const Lines = ({ lines, ...props }: TextProps): ReactNode => {
    if (lines) seen.push(lines);
    return <Text {...props} />;
  };
  const stream = mount({ joinText: true, components: { text: Lines } });
  stream.draw('a\n\n- b\n- c\n- d');
  stream.draw('a\n\n- b\n- c\n- d more');
  const [before, after] = [seen[0], seen.at(-1)];
  expect(after).toHaveLength(4);
  expect(after?.map((line, i) => line === before?.[i])).toEqual([true, true, true, false]);
});

test('keeps joined elements without changing earlier snapshots', () => {
  const seen: { lines: readonly TextLine[]; children: readonly unknown[] }[] = [];
  const Lines = ({ lines, ...props }: TextProps): ReactNode => {
    if (lines && Array.isArray(props.children)) seen.push({ lines, children: props.children });
    return <Text {...props} />;
  };
  const stream = mount({ joinText: true, components: { text: Lines } });
  stream.draw('# Title\n\nfirst\n\nsecond');
  const before = seen.at(-1);
  stream.draw('# Title\n\nfirst\n\nsecond half');
  const after = seen.at(-1);
  expect(after?.children.map((child, i) => child === before?.children[i])).toEqual([
    true,
    true,
    false,
  ]);
  expect(before?.lines[2]?.children).toEqual(['second']);
  expect(after?.lines[2]?.children).toEqual(['second half']);
  stream.draw('# Title\n\nfirst\n\nsecond half', { styles: { root: { gap: 24 } } });
  expect(seen.at(-1)?.lines[1]?.space).toBe(24);
  expect(before?.lines[1]?.space).toBe(12);
  expect(before?.children).toHaveLength(3);
});

test('moves the heading role when another line joins it', () => {
  const stream = mount({ joinText: true });
  for (const text of ['# Title', '# Title\n\nmore', '# Title\n\n> quote']) {
    const element = stream.draw(text);
    expect(element.querySelectorAll('[role=header]')).toHaveLength(1);
    expect(element.querySelector('[role=header]')?.textContent).toBe('Title');
  }
});

test('gives `Text` no lines', () => {
  const drawn = once('a\n\nb', { joinText: true });
  expect(drawn.querySelector('[lines]')).toBe(null);
});

test('keeps the space between joined blocks', () => {
  const styles = { root: { gap: 14 }, list: { gap: 0 } };
  const drawn = once('a\n\n- b\n- c', { joinText: true, styles });
  expect(lines(drawn)).toEqual(['a\n\n• b\n• c']);
  const gaps = [...drawn.querySelectorAll('rn-text')].filter((text) => text.textContent === '\n');
  expect(gaps.map((gap) => styleOf(gap).lineHeight)).toEqual([undefined, 14, undefined]);
});

test('does not join what is no text', () => {
  const props = {
    joinText: true,
    tags: { card: Card },
    components: { img: ({ alt }: { alt: string }) => <View>{<Text>{alt}</Text>}</View> },
  };
  const text =
    'a\n\n<card>1</card>\n\nb\n\n![c](https://example.com/c.png)\n\n- d\n\n  ```\n  e\n  ```\n\nf';
  const drawn = once(text, props);
  check(drawn, text);
  expect(lines(drawn)).toEqual(['a', ' 1', 'b', 'c', '•', 'd', 'e', 'f']);
});

test('begins another text in a long answer, and keeps those before it', () => {
  const paragraph = `${'word '.repeat(700)}end`;
  const stream = mount({ joinText: true });
  stream.draw([paragraph, paragraph, paragraph].join('\n\n'));
  const [first, ...others] = stream.element.querySelectorAll(':scope > rn-view > rn-text');
  expect(others).toHaveLength(1);
  stream.draw([paragraph, paragraph, paragraph, 'more'].join('\n\n'));
  expect(stream.element.querySelector('rn-text')).toBe(first);
  expect(lines(stream.element)[1]).toBe(`${paragraph}\n\nmore`);
});

test('draws your links', () => {
  const A = ({ href, title, text, children }: LinkProps) => (
    <Text>
      {`${href}|${title ?? ''}|${text}|`}
      {children}
    </Text>
  );
  const drawn = once('See [a *b*](/c "d"), [e](javascript:f) and <https://example.com>.', {
    components: { a: A },
  });
  expect(drawn.textContent).toBe(
    'See /c|d|a b|a b, e and https://example.com||https://example.com|https://example.com.',
  );
  check(drawn, 'links');
});

test('gives your links and cells what you need for a label', () => {
  const texts: string[] = [];
  const onLinkPress = vi.fn();
  const components = {
    a: ({ text, onPress }: LinkProps) => {
      texts.push(text);
      return (
        <Text accessibilityRole="link" onPress={onPress}>
          {text}
        </Text>
      );
    },
    table: ({ rows }: TableProps) => {
      texts.push(...rows.flat().map(({ text }) => text));
      return null;
    },
    img: () => <View />,
  };
  const text = '[![logo](https://a.b/c.png)](/d)\n\n| a |\n| - |\n| one<br>**two** |';
  const drawn = once(text, { components, onLinkPress });
  expect(texts).toEqual(['logo', 'one\ntwo']);
  act(() => {
    drawn.querySelector<HTMLElement>('[role=link]')?.click();
  });
  expect(onLinkPress).toHaveBeenCalledExactlyOnceWith('/d');
});

test('draws your tables, with the same row while it does not change', () => {
  const seen: TableProps[] = [];
  const Own = (props: TableProps) => {
    seen.push(props);
    return (
      <View>
        {[props.header, ...props.rows].flat().map((cell, i) => (
          <Text key={i}>{cell.children}</Text>
        ))}
      </View>
    );
  };
  const stream = mount({ components: { table: Own }, html });
  stream.draw('| a | b |\n| - | -: |\n| 1 | **2** |\n');
  const drawn = stream.draw('| a | b |\n| - | -: |\n| 1 | **2** |\n| 3 | 4 |\n');
  expect(lines(drawn)).toEqual(['a', 'b', '1', '2', '3', '4']);
  const [before, now] = [seen[0], seen.at(-1)];
  expect(now?.header.map(({ text, align }) => [text, align])).toEqual([
    ['a', undefined],
    ['b', 'right'],
  ]);
  expect(now?.rows).toHaveLength(2);
  expect(now?.header).toBe(before?.header);
  expect(now?.rows[0]).toBe(before?.rows[0]);
  expect(before?.rows).toHaveLength(1);
  once('<table><tr><td colspan="2"><p>w</p></td></tr></table>', {
    components: { table: Own },
    html,
  });
  expect(seen.at(-1)).toMatchObject({ header: [], rows: [[{ text: 'w', span: 2, block: true }]] });
});

test.each([false, true])('draws any part your way, joined: %s', (joinText) => {
  const part: DrawPart = (part, draw) => {
    if (part.kind === 'text') return part.text.includes('$A') ? <Text>[A]</Text> : undefined;
    if (part.kind !== 'element') return undefined;
    if (part.name === 'blockquote') return <View>{draw(part.children)}</View>;
    if (part.name === 'li' && part.children.length > 1) return <Text>{'own item'}</Text>;
    if (part.name === 'em') return draw(part.children);
    if (part.name === 'del') return null;
    return undefined;
  };
  const drawn = once('a *b* ~~c~~ **$A**\n\n> q\n\n- d\n- e\n  - f', {
    part,
    joinText,
    components: { text: Strict },
  });
  check(drawn, 'parts');
  expect(lines(drawn)).toEqual(['a b  [A]', 'q', '•', 'd', 'own item']);
});

test('uses the new marker even for the same custom list items', () => {
  let items: readonly Part[] | undefined;
  const part: DrawPart = (one, draw) => {
    if (one.kind !== 'element' || one.name !== 'ol') return undefined;
    items ??= one.children;
    return draw(items);
  };
  const stream = mount({ part });
  expect(lines(stream.draw('2. one\n3. two'))).toEqual(['2.', 'one', '3.', 'two']);
  expect(lines(stream.draw('7. seven'))).toEqual(['7.', 'one', '8.', 'two']);
});

test.each([false, true])('uses current settings in reused blocks, joined: %s', (joinText) => {
  const [before, after] = [vi.fn(), vi.fn()];
  const quote =
    (words: string): DrawPart =>
    (part) =>
      part.kind === 'element' && part.name === 'blockquote' ? words : undefined;
  const stream = mount({ joinText, onLinkPress: before, part: quote('old') });
  const source = '> note\n\n[read](/a)\n\nend';
  stream.draw(source);
  const element = stream.draw(source + 'ing', { onLinkPress: after });
  act(() => element.querySelector<HTMLElement>('[role=link]')?.click());
  expect(before).not.toHaveBeenCalled();
  expect(after).toHaveBeenCalledExactlyOnceWith('/a');
  const part = quote('new');
  stream.draw(source + 'ing', { part });
  expect(lines(element)[0]).toBe('new');
  const styles = { text: { fontSize: 21 } };
  stream.draw(source + 'ing', { part, styles });
  expect(styleOf(find(element, 'new'))).toMatchObject({ fontSize: 21 });
  stream.draw(source + 'ing', { part, styles, onLinkPress: undefined });
  expect(element.querySelector('[role=link]')).toBeNull();
});

test('asks for a part once, and again only when it changes', () => {
  const asked: string[] = [];
  const part: DrawPart = (part) => {
    if (part.kind === 'element' && part.name === 'p') asked.push(JSON.stringify(part.children));
    return undefined;
  };
  const stream = mount({ part, joinText: true });
  for (const text of ['one\n\ntwo', 'one\n\ntwo\n\nthree', 'one\n\ntwo\n\nthree.'])
    stream.draw(text, { streaming: false });
  expect(asked.filter((text) => text.includes('one'))).toHaveLength(1);
});

test('draws only the last line of joined text again', () => {
  const drawn: string[] = [];
  const Seen = ({ text }: TagProps): ReactNode => {
    drawn.push(text);
    return <Text>{text}</Text>;
  };
  const stream = mount({ joinText: true, tags: { seen: Seen } });
  let text =
    'x <seen>one</seen>\n\n- y <seen>two</seen>\n- z\n\n  <b>\n\n1. [ ] <seen>three</seen> a\n\n';
  stream.draw(text);
  const before = drawn.length;
  for (const chunk of ['The', ' end', ' of **it', '**']) stream.draw((text += chunk));
  expect(before).toBe(3);
  expect(drawn).toHaveLength(3);
});

test.each(['- a\n- [x] b\n  1. c', '3. a\n4. b', '| a | b |\n| - | - |\n| 1 | 2 |'])(
  'puts a view of yours around %j',
  (text) => {
    const part: DrawPart = (part, draw) =>
      part.kind === 'element' && ['ul', 'ol', 'table'].includes(part.name) ? (
        <View>{draw(part.children)}</View>
      ) : undefined;
    const drawn = once(text, { part });
    check(drawn, text);
    expect(lines(drawn)).toEqual(lines(once(text)));
  },
);

test('puts words of yours in a text, wherever they are', () => {
  const part: DrawPart = (part, draw) => {
    if (part.kind === 'tag') return draw(part.children);
    if (part.kind !== 'element') return undefined;
    if (part.name === 'img') return <>{`[${String(part.props.alt)}]`}</>;
    if (part.name === 'blockquote') return 'quote';
    return part.name === 'li' ? draw(part.children) : undefined;
  };
  const props = { part, tags: { card: Card }, components: { img: () => <View /> } };
  const text = 'a <card>b</card>\n\n<card>c</card>\n\n![d](https://a.b/c.png)\n\n> e\n\n- f **g**';
  const drawn = once(text, props);
  check(drawn, text);
  expect(lines(drawn)).toEqual(['a b', 'c', '[d]', 'quote', 'f g']);
});

test('does not draw joined text again when a list or another text grows', () => {
  const Count = vi.fn(({ children }: TextProps): ReactNode => <Text>{children}</Text>);
  const asked = vi.fn<DrawPart>(() => undefined);
  const stream = mount({ joinText: true, components: { text: Count }, part: asked });
  const paragraph = `${'word '.repeat(1900)}end`;
  const items = Array.from({ length: 50 }, (_, i) => `- [ ] item ${String(i)}\n  - inner`);
  const text = `${paragraph}\n\n${paragraph}\n\n${items.join('\n')}`;
  stream.draw(text);
  Count.mockClear();
  asked.mockClear();
  stream.draw(`${text} more`);
  expect(Count.mock.calls.length).toBeLessThan(20);
  expect(asked.mock.calls.length).toBeLessThan(10);
});

test('begins another text in a long list too', () => {
  const text = Array.from({ length: 3000 }, (_, i) => `- item ${String(i)}`).join('\n');
  const drawn = lines(once(text, { joinText: true }));
  expect(drawn.length).toBeGreaterThan(2);
  expect(drawn.every((one) => one.length < 25_000)).toBe(true);
  expect(drawn.join('').match(/item \d+/g)).toHaveLength(3000);
});

test('says that a joined text is a heading if there is nothing else in it', () => {
  const [title] = once('# One\n\n> two', { joinText: true }).querySelectorAll('rn-text');
  expect(title?.getAttribute('role')).toBe('header');
});

test('keeps the space of a quote between joined blocks', () => {
  const styles = { blockquote: { gap: 30 } };
  const drawn = once('> a\n>\n> b', { joinText: true, styles });
  const gaps = [...drawn.querySelectorAll('rn-text')].filter((text) => text.textContent === '\n');
  expect(gaps.map((gap) => styleOf(gap).lineHeight)).toEqual([undefined, 30]);
});
