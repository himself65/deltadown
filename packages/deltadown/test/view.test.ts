import { createMarkdownExtension } from 'deltadown';
import { createView, decode, type TagProps, type View } from 'deltadown/view';
import { Marked } from 'marked';
import { expect, test } from 'vitest';

const options = {
  tags: { source: { attributes: ['url', 'title', 'open'] }, 'source-list': {} },
};

function tagsOf(views: readonly View[]): TagProps[] {
  return views.flatMap((view) => {
    if (view.kind === 'text') return [];
    return view.kind === 'tag' ? [view.props] : tagsOf(view.children);
  });
}
const textOf = (views: readonly View[]): string =>
  views.map((view) => (view.kind === 'text' ? view.text : textOf(view.children))).join('');

const read = (text: string, streaming = true) =>
  createView({ options, pendingTags: true }).update(text, streaming);
const pending = (attributes: Record<string, string> = {}, name = 'source') => [
  { name, text: '', attributes, done: false, pending: true },
];

test.each([
  ['<source ', {}],
  ['<source/', {}],
  ['<SOURCE url="https://example.com/a?b', {}],
  ['<source url="a&amp;b"', { url: 'a&b' }],
  ["<source url='a' title=\"b c", { url: 'a' }],
  ['<source url = "a" title =', { url: 'a' }],
  ['<source other="x" url="a" ', { url: 'a' }],
  ['<source url="a" url="b" ', { url: 'a' }],
  ["<source url=\"a title='b' ", {}],
  // Without quotes, the value can still grow.
  ['<source url=a', {}],
  ['<source url=a ', { url: 'a' }],
  // It can still get a value.
  ['<source open', {}],
  ['<source open ', {}],
  ['<source open u', { open: '' }],
  ['<source\nurl="a"\ntitle="b', { url: 'a' }],
])('knows the complete attributes of %j', (text, attributes) => {
  expect(tagsOf(read(`Up 4% ${text}`))).toEqual(pending(attributes));
  expect(textOf(read(`Up 4% ${text}`))).toBe('Up 4% ');
});

test.each([
  'A <source',
  'A <source-',
  'A <other url="x',
  'A <sources url="x',
  'A `<source url="x',
  'A `<source url="x`',
  'A ``<source url="x` ',
  '```\n<source url="x',
  '    <source url="x',
  'A \\<source url="x',
  'A <!-- <source url="x',
  'A <source url="x" /bad',
])('draws no tag for %j', (text) => {
  expect(tagsOf(read(text))).toEqual([]);
});

test.each([
  '# A ',
  '- A\n- B ',
  '> A ',
  '**A ',
  '[A ',
  '| A ',
  '| A |\n| - |\n| B ',
  '- **A** and *B ',
])('draws a tag that is still arriving after %j', (before) => {
  expect(tagsOf(read(`${before}<source url="a" title="b]`))).toEqual(pending({ url: 'a' }));
});

test('is off by default, and at the end of the text', () => {
  const text = 'A <source url="a';
  expect(tagsOf(createView({ options }).update(text))).toEqual([]);
  expect(tagsOf(read(text, false))).toEqual([]);
  const view = createView({ options, pendingTags: true });
  expect(tagsOf(view.update(text))).toHaveLength(1);
  expect(tagsOf(view.update(text, false))).toEqual([]);
});

test('has the tag at the same place from the end of its name on', () => {
  const view = createView({ options, pendingTags: true });
  const text = 'A **b** <source url="https://example.com/a_b*c?d=[e]&f" title="x">Text</source> c';
  const start = text.indexOf('<source') + '<source'.length;
  for (let end = 1; end <= text.length; end++) {
    const [paragraph] = view.update(text.slice(0, end));
    const at = paragraph?.kind === 'element' ? paragraph.children.findIndex(isTag) : -1;
    expect(at, text.slice(0, end)).toBe(end > start ? 3 : -1);
    const [tag] = tagsOf(paragraph ? [paragraph] : []);
    expect(tag?.pending, text.slice(0, end)).toBe(
      end > start && end <= text.indexOf('>') ? true : undefined,
    );
  }
});
const isTag = (view: View) => view.kind === 'tag';

function children(view: View | undefined) {
  if (view?.kind !== 'element') throw Error('Expected an element');
  return view.children;
}

test('keeps settled items and rows, including the header, when the last text changes', () => {
  for (const source of [
    '- [x] 确认 **设备**\n- [ ] Check prices',
    '| A | B |\n| - | - |\n| C | D |\n| E | F',
  ]) {
    const view = createView();
    const before = view.update(source);
    const old = children(before[0]);
    const next = children(view.update(source + '!')[0]);
    expect(next[0]).toBe(old[0]);
    expect(next[1]).not.toBe(old[1]);
    if (source.startsWith('|')) expect(children(next[1])[0]).toBe(children(old[1])[0]);
    expect(before).toEqual(createView().update(source));
  }
});

test('a note appearing and disappearing invalidates cached cells and items', () => {
  const settings = { options: { footnotes: true } };
  const view = createView(settings);
  const source = '- Check[^n]\n- next\n\n| A |\n| - |\n| Cell[^n] |';
  const before = view.update(source);
  const defined = source + '\n\n[^n]: note';
  const after = view.update(defined);
  expect(after).toEqual(createView(settings).update(defined));
  expect(textOf(after)).not.toContain('[^n]');
  expect(textOf(before)).toContain('Cell[^n]');
  expect(view.update(source)).toEqual(before);
});

test('an ignored mark does not move the cursor for later tokens or nested marks', () => {
  const input = 'snake_case **bold** *open [label';
  const view = createView();
  const before = view.update(input);
  const last = children(before[0]).at(-1);
  expect(last).toMatchObject({ kind: 'element', name: 'em' });
  expect(textOf(before)).toBe('snake_case bold open label');
  expect(view.update(input + '](/url)*')).toEqual(read(input + '](/url)*'));
  expect(view.update(input)).toEqual(before);
});

test.each([
  '![The $$E=mc^2$$ plot[^1]](/u)',
  '![The $$E=mc^2$$ plot[^1]][a]\n\n[a]: /u',
  '![**The \\(x\\)** and \\[y\\]*[^b]* in ![$z$[^1]](/v)](/u)',
  '![$a<b$ & "$c$" $d &lt; e$](/u)',
])('the alternative text of %j is the same in HTML', (source) => {
  const syntax = { math: { singleDollar: true }, footnotes: true };
  const html = new Marked(createMarkdownExtension(syntax)).parse(source, { async: false });
  const alt = decode(/ alt="([^"]*)"/.exec(html)?.[1] ?? '');
  const views = createView({ options: syntax, images: true }).update(source, false);
  expect(views).toMatchObject([{ name: 'p', children: [{ name: 'img', props: { alt } }] }]);
});
