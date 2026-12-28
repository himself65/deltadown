# @deltadown/solid

Draws Markdown that is still arriving with Solid. What did not change does not run again. It needs Solid 2.

```tsx
import { Markdown } from '@deltadown/solid';
import '@deltadown/solid/styles.css';

<div class="deltadown">
  <Markdown text={answer()} streaming={streaming()} />
</div>
```

Give it the complete text so far with every update. It finds the new part itself and keeps the elements of the parts that are finished. The output is plain elements: no wrapper and no styles of its own. The styles are for an element with the class `deltadown` around it, and you can leave them out.

Install it with `deltadown` and Marked 18:

```sh
npm install marked@18 deltadown @deltadown/solid
```

Marked 18.4.3 and 18.4.4 are fast. With any other Marked 18 the result is the same, but every update reads the complete text again. In development a message on the console says so. To notice it when Marked is updated, add this to your tests:

```js
import { createIncrementalLexer } from 'deltadown';

test('Marked is a version that deltadown reads incrementally', () => {
  expect(createIncrementalLexer().incremental).toBe(true);
});
```

`solid-js` and `@solidjs/web` 2 are peer dependencies.

## Props

| Prop | What it does |
| --- | --- |
| `text` | The complete text so far |
| `streaming` | `true` by default. Pass `false` with the last text: a `**` that was never closed is shown as it is |
| `tags` | Components for your own tags, by tag name |
| `pendingTags` | Draws a tag while its opening tag is still arriving, with `pending`. Off by default |
| `components` | Your components or element names in place of the plain elements, by element name. Also `codeBlock` and `math` |
| `part` | A function that finds a component for any part. For `undefined`, the part is drawn as usual |
| `options` | The grammar, as for `createIncrementalLexer`. Compared by value |
| `html` | Pass `html` from this package to draw the HTML in the text, without anything that can run |
| `id` | The start of the ids of footnotes. By default an id that Solid makes |

Define your components outside of the props. A function that is written in place can be a new one after an update, and then its part is made again.

## Components

```tsx
const Stock = (props) => <stock-price loading={!props.done}>{props.text}</stock-price>;
const Code = (props) => <Editor code={props.code} language={props.language} />;

<Markdown
  text={answer()}
  options={{ tags: { reference: { attributes: ['url'] } } }}
  tags={{ stock: Stock, reference: Source }}
  components={{ h1: 'h2', img: 'img', codeBlock: Code }}
/>
```

| Component | Its props |
| --- | --- |
| In `tags` | `name`, `text`, `attributes`, `done` |
| `codeBlock` | `code`, `language`, `meta`, `done` |
| `math`, with `options={{ math: true }}` | `text`, `display`, `done` |
| For an element | Its attributes by their names in HTML, and `children` |

The props are reactive. A component is made once and stays while its text grows, so read `props.text` where you use it and do not destructure the props. Check addresses in `attributes` before you use them: they come from the model.

## Any other part

`part` gets the content itself, at any depth. This draws quotes as notes:

```tsx
import type { DrawPart, PartProps } from '@deltadown/solid';

const Note = (props: PartProps) => (
  <aside>
    <props.draw parts={props.part.kind === 'text' ? [] : props.part.children} />
  </aside>
);

// <Markdown text={props.text} part={part} />
export const part: DrawPart = (part) =>
  part.kind === 'element' && part.name === 'blockquote' ? Note : undefined;
```

For `undefined` the part is drawn as usual, and for `null` not at all. [More about `part`](https://deltadown.dev/en/docs/frameworks/#part)

## On the server

`renderToString` works, and `hydrate` takes over the elements. The tests do both without the Solid compiler. The package has no JSX inside, so one build is for the server and the browser.

## What it leaves out

- Links with a protocol other than `http`, `https`, `mailto` and `tel` are shown as text.
- Pictures are shown as their text until you pass `components={{ img: 'img' }}`. The address of a picture can carry what the model knows to any server.
- HTML in the text is shown as text, except for `<br>`, until you pass `html`.

[MIT](LICENSE)
