# @deltadown/svelte

Draws Markdown that is still arriving, with Svelte 5. What did not change is not drawn again.

```svelte
<script>
  import { Markdown } from '@deltadown/svelte';
  import '@deltadown/svelte/styles.css';

  const { answer, streaming } = $props();
</script>

<div class="deltadown">
  <Markdown text={answer} {streaming} />
</div>
```

Give it the complete text so far with every update. The output is plain elements: no wrapper and no styles of its own. For the styles, put it in an element with the class `deltadown`.

Install it with `deltadown` and Marked 18:

```sh
npm install marked@18 deltadown @deltadown/svelte
```

Marked 18.4.3 and 18.4.4 are fast. With any other Marked 18 the result is the same, but every update reads the complete text again. In development a message on the console says so. To notice it when Marked is updated, add this to your tests:

```js
import { createIncrementalLexer } from 'deltadown';

test('Marked is a version that deltadown reads incrementally', () => {
  expect(createIncrementalLexer().incremental).toBe(true);
});
```

It needs Svelte 5.20 or later. It also draws on the server, and takes over that page in the browser.

## Props

| Prop | What it does |
| --- | --- |
| `text` | The complete text so far |
| `streaming` | `true` by default. Pass `false` with the last text: a `**` that was never closed is then shown as it is |
| `tags` | Components for your own tags, by tag name |
| `pendingTags` | Draws a tag while its opening tag is still arriving, with `pending`. Off by default |
| `components` | Your components or element names in place of the plain elements, by name. Also `codeBlock` and `math` |
| `part` | A function that finds a component for any part. For `undefined`, the part is drawn as usual |
| `options` | The grammar, as for `createIncrementalLexer` |
| `html` | Pass `html` from this package to draw the HTML in the text, without anything that can run |
| `id` | The start of the ids of footnotes. By default every component has its own |

You can write the objects in place. New objects with the same entries do not draw anything again.

## Components

```svelte
<Markdown
  text={answer}
  {streaming}
  options={{ tags: { reference: { attributes: ['url'] } } }}
  tags={{ stock: Stock, reference: Reference }}
  components={{ h1: 'h2', a: Link, img: 'img', codeBlock: Code }}
/>
```

| Component for | Props |
| --- | --- |
| A tag | `name`, `text`, `attributes`, `done` |
| `codeBlock` | `code`, `language`, `meta`, `done` |
| `math`, with `options={{ math: true }}` | `text`, `display`, `done` |
| An element, such as `a` | Its attributes, and the snippet `children` if it can contain something |

`done` is `false` until the closing tag, fence or mark has arrived. `Stock.svelte` can be:

```svelte
<script lang="ts">
  import type { TagProps } from '@deltadown/svelte';

  const { text, done }: TagProps = $props();
</script>

<b class:loading={!done}>{text}</b>
```

Check the attributes of a tag before you use them as an address: they come from the model.

## Any other part

`part` gets the content itself, at any depth. This draws quotes as notes:

```svelte
<script lang="ts">
  import type { PartProps } from '@deltadown/svelte';

  // Answer.svelte: <Markdown {text} {part} /> with
  // const part: DrawPart = (part) =>
  //   part.kind === 'element' && part.name === 'blockquote' ? Note : undefined;
  let { part, draw }: PartProps = $props();
</script>

<aside>{@render draw(part.kind === 'text' ? [] : part.children)}</aside>
```

For `undefined` the part is drawn as usual, and for `null` not at all. [More about `part`](https://deltadown.dev/en/docs/frameworks/#part)

## What it leaves out

- Links with a protocol other than `http`, `https`, `mailto` and `tel` are shown as text.
- Pictures are shown as their text until you pass `components={{ img: 'img' }}`. The address of a picture can carry what the model knows to any server.
- HTML in the text is shown as text, except for `<br>`, until you pass `html`.

[MIT](LICENSE)
