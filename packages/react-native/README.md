# @deltadown/react-native

Draws Markdown that is still arriving with native components. What did not change is not drawn again. It has no native code of its own.

```tsx
import { Markdown } from '@deltadown/react-native';

<Markdown streaming={streaming}>{answer}</Markdown>
```

Give it the complete text so far with every update. It finds the new part itself. Put it in your own `ScrollView` or list, with one `<Markdown>` for each message.

Install it with `deltadown` and Marked 18:

```sh
npm install marked@18 deltadown @deltadown/react-native
```

Marked 18.4.3 and 18.4.4 are fast. With any other Marked 18 the result is the same, but every update reads the complete text again. In development a message on the console says so. To notice it when Marked is updated, add this to your tests:

```js
import { createIncrementalLexer } from 'deltadown';

test('Marked is a version that deltadown reads incrementally', () => {
  expect(createIncrementalLexer().incremental).toBe(true);
});
```

It needs React 19 and React Native 0.79 or newer.

## Props

| Prop | What it does |
| --- | --- |
| `children` | The complete text so far |
| `streaming` | `true` by default. Pass `false` with the last text: a `**` that was never closed is shown as it is |
| `styles` | Your styles, added to the ones that are there |
| `colorScheme` | `light` or `dark`. By default the setting of the system |
| `onLinkPress` | Opens a link. By default the system does, and links without a protocol are text |
| `selectable` | Lets readers select text |
| `joinText` | Puts paragraphs, headings and lists that follow each other in one text, so that a selection can go across them |
| `tags` | Components for your own tags, by tag name |
| `pendingTags` | Draws a tag while its opening tag is still arriving, with `pending`. Off by default |
| `components` | Your components for `a`, `table`, `text`, `codeBlock`, `math` and `img` |
| `part` | A function that draws any part your way. For `undefined`, it is drawn as usual |
| `options` | The grammar, as for `createIncrementalLexer`. Compared by value |
| `html` | Pass `html` from this package to draw the HTML in the text, without anything that can run |

Define your components outside of the component that draws `<Markdown>`. One that is written in place is a new one with every update, and then everything is drawn again.

## Styles

```tsx
<Markdown styles={{ text: { fontSize: 17, lineHeight: 26 }, a: { color: '#2563eb' }, root: { gap: 16 } }}>
  {answer}
</Markdown>
```

| Styles | For |
| --- | --- |
| `root`, `text` | The whole answer, and all of its text |
| `h1` to `h6`, `strong`, `em`, `del`, `a`, `code` | Text |
| `pre`, `preText` | The box of a block of code, and its text |
| `list`, `item`, `marker`, `itemContent`, `checkbox` | Lists and tasks |
| `table`, `tr`, `td`, `th` | Tables. All columns have the same width, 120 or more: set `td: { width }` |
| `blockquote`, `hr` | Quotes and lines |

## Components

```tsx
const Weather = ({ text, attributes }: TagProps) => (
  <View style={styles.card}>
    <Text>{attributes.day}</Text>
    <Text>{text}</Text>
  </View>
);

const options = { tags: { weather: { attributes: ['day'] } } };
const tags = { weather: Weather };

<Markdown options={options} tags={tags}>{answer}</Markdown>
```

| Component | Its props |
| --- | --- |
| In `tags` | `name`, `text`, `attributes`, `done` |
| `codeBlock` | `code`, `language`, `meta`, `done` |
| `math`, with `options={{ math: true }}` | `text`, `display`, `done` |
| `img` | `src`, `alt`, `title` |
| `a` | `href`, `title`, `text`, `children`, `onPress` |
| `table` | `header` and `rows` with cells: `text`, `align`, `span`, `children`, `block` |
| `text`, in place of `Text` | `children`, `style`, `selectable`, `onPress`, `accessibilityRole`, `nested`, and `lines` in joined text |

A tag that is alone in its paragraph can be as wide as the answer. A tag inside a sentence is part of the text: use `<Text>` there. Check `attributes` before you use them: they come from the model.

## Any other part

`part` gets the content itself, at any depth. This draws quotes as notes:

```tsx
const part: DrawPart = (part, draw) =>
  part.kind === 'element' && part.name === 'blockquote' ? (
    <View style={styles.note}>{draw(part.children)}</View>
  ) : undefined;

<Markdown part={part}>{answer}</Markdown>
```

For `undefined` the part is drawn as usual, and for `null` not at all. [More about `part`](https://deltadown.dev/en/docs/react-native/#part)

## What it leaves out

- Links with a protocol other than `http`, `https`, `mailto` and `tel` are shown as text.
- Pictures are shown as their text until you pass `components={{ img }}`. The address of a picture can carry what the model knows to any server.
- HTML in the text is shown as text, except for `<br>`, until you pass `html`.
- Colors for code, copy buttons and formulas are up to your components.

[MIT](LICENSE)
