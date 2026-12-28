# @deltadown/dom

Draws Markdown that is still arriving into an element. No framework. What did not change is not touched.

```js
import { createMarkdown } from '@deltadown/dom';
import '@deltadown/dom/styles.css';

const answer = createMarkdown(document.querySelector('#answer'));

for await (const chunk of stream) answer.write(chunk);
answer.end();
```

For the styles, give the element the class `deltadown`. Without them the output is plain elements.

Install it with `deltadown` and Marked 18:

```sh
npm install marked@18 deltadown @deltadown/dom
```

Marked 18.4.3 and 18.4.4 are fast. With any other Marked 18 the result is the same, but every update reads the complete text again. In development a message on the console says so. To notice it when Marked is updated, add this to your tests:

```js
import { createIncrementalLexer } from 'deltadown';

test('Marked is a version that deltadown reads incrementally', () => {
  expect(createIncrementalLexer().incremental).toBe(true);
});
```

## The three methods

| Method | What it does |
| --- | --- |
| `write(chunk)` | Adds the next piece of the text |
| `update(text, streaming)` | Takes the complete text so far, in place of `write`. Pass `false` with the last one |
| `end()` | The text is complete: a `**` that was never closed is shown as it is |

## Settings

`createMarkdown(element, settings)` takes:

| Setting | What it does |
| --- | --- |
| `tags` | Functions that make the elements for your own tags, by tag name |
| `pendingTags` | Draws a tag while its opening tag is still arriving, with `pending`. Off by default |
| `components` | Other elements in place of the plain ones, by name. Also `codeBlock` and `math` |
| `part` | A function that draws any part your way. For `undefined`, it is drawn as usual |
| `options` | The grammar, as for `createIncrementalLexer` |
| `html` | Pass `html` from this package to draw the HTML in the text, without anything that can run |
| `id` | The start of the ids of footnotes, if a page has more than one text |

A function gets the values and, when they change, the element that it made before. Change that one and return it, or return a new one:

```js
createMarkdown(element, {
  options: { tags: { reference: { attributes: ['url'] } } },
  tags: {
    stock: ({ text, done }, last = document.createElement('stock-price')) => {
      last.textContent = text;
      last.toggleAttribute('loading', !done);
      return last;
    },
  },
  components: {
    img: 'img',
    codeBlock: ({ code, language, done }, last) => drawCode(code, language, done, last),
  },
});
```

## Any other part

`part` gets the content itself, at any depth. This draws quotes as notes:

```ts
import { createMarkdown, type DrawPart } from '@deltadown/dom';

const part: DrawPart = (part, draw, last) => {
  if (part.kind !== 'element' || part.name !== 'blockquote') return undefined;
  const note = last ?? document.createElement('aside');
  draw(note, part.children);
  return note;
};

export const start = (root: Element) => createMarkdown(root, { part });
```

For `undefined` the part is drawn as usual, and for `null` not at all. [More about `part`](https://deltadown.dev/en/docs/frameworks/#part)

## What it leaves out

- Links with a protocol other than `http`, `https`, `mailto` and `tel` are shown as text.
- Pictures are shown as their text until you pass `components: { img: 'img' }`. The address of a picture can carry what the model knows to any server.
- HTML in the text is shown as text, except for `<br>`, until you pass `html`.

[MIT](LICENSE)
