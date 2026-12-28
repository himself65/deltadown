# @deltadown/vue

Draws Markdown that is still arriving with Vue 3.5. What did not change is not drawn again.

```vue
<script setup>
import { Markdown } from '@deltadown/vue';
import '@deltadown/vue/styles.css';

defineProps(['answer', 'streaming']);
</script>

<template>
  <div class="deltadown">
    <Markdown :text="answer" :streaming="streaming" />
  </div>
</template>
```

Give it the complete text so far with every update. The output is plain elements without a wrapper. The styles are optional and belong to the class `deltadown`.

Install it with `deltadown` and Marked 18:

```sh
npm install marked@18 deltadown @deltadown/vue
```

Marked 18.4.3 and 18.4.4 are fast. With any other Marked 18 the result is the same, but every update reads the complete text again. In development a message on the console says so. To notice it when Marked is updated, add this to your tests:

```js
import { createIncrementalLexer } from 'deltadown';

test('Marked is a version that deltadown reads incrementally', () => {
  expect(createIncrementalLexer().incremental).toBe(true);
});
```

## Props

| Prop | What it does |
| --- | --- |
| `text` | The complete text so far |
| `streaming` | `true` by default. Pass `false` with the last text: a `**` that was never closed is then shown as it is |
| `tags` | Components for your own tags, by tag name |
| `pendingTags` | Draws a tag while its opening tag is still arriving, with `pending`. Off by default |
| `components` | Your components or element names in place of the plain elements, by element name. Also `codeBlock` and `math` |
| `part` | A function that draws any part your way. For `undefined`, it is drawn as usual |
| `options` | The grammar, as for `createIncrementalLexer` |
| `html` | Pass `html` from this package to draw the HTML in the text, without anything that can run |
| `id` | The start of the ids of footnotes. By default it comes from `useId` |

You can write the objects in the template. New objects with the same entries do not draw anything again. Define the components themselves outside of it: a new function is a new component.

## Your components

```vue
<script setup>
import { Markdown } from '@deltadown/vue';
import CodeBlock from './CodeBlock.vue';
import StockPrice from './StockPrice.vue';

defineProps(['answer']);
</script>

<template>
  <Markdown
    :text="answer"
    :options="{ tags: { stock: { attributes: ['currency'] } } }"
    :tags="{ stock: StockPrice }"
    :components="{ codeBlock: CodeBlock, h1: 'h2', img: 'img' }"
  />
</template>
```

| Component | Its props |
| --- | --- |
| In `tags` | `name`, `text`, `attributes`, `done` |
| `codeBlock` | `code`, `language`, `meta`, `done` |
| `math`, with `options.math` | `text`, `display`, `done` |
| Any other in `components` | The attributes by their names in HTML. What the element contains is in the default slot |

`done` is `false` until the closing mark has arrived.

## Any other part

`part` gets the content itself, at any depth. This draws quotes as notes:

```ts
import type { DrawPart } from '@deltadown/vue';
import { h } from 'vue';

// <Markdown :text="text" :part="part" />
export const part: DrawPart = (part, draw) =>
  part.kind === 'element' && part.name === 'blockquote'
    ? h('aside', draw(part.children))
    : undefined;
```

For `undefined` the part is drawn as usual, and for `null` not at all. [More about `part`](https://deltadown.dev/en/docs/frameworks/#part)

## On the server

It works with `@vue/server-renderer`, and the browser takes over the elements that are there. If a page has more than one Vue application, set `app.config.idPrefix` or `id`, so that footnotes do not get the same ids.

## What it leaves out

- Links with a protocol other than `http`, `https`, `mailto` and `tel` are shown as text.
- Pictures are shown as their text until you pass `components: { img: 'img' }`. The address of a picture can carry what the model knows to any server.
- HTML in the text is shown as text, except for `<br>`, until you pass `html`.

[MIT](LICENSE)
