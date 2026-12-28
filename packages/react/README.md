# @deltadown/react

Draws Markdown that is still arriving. What did not change is not drawn again.

```tsx
import { Markdown } from '@deltadown/react';

<Markdown>{answer}</Markdown>
```

Give it the complete text so far with every update. It finds the new part itself, reads it with [deltadown](https://deltadown.dev) and keeps every element whose text did not change. The output is plain elements: no wrapper, no classes of its own, no styles.

With styles, buttons, line numbers and a check before a link opens:

```tsx
import { StyledMarkdown } from '@deltadown/react/ui';
import '@deltadown/react/styles.css';

<StyledMarkdown streaming={streaming}>{answer}</StyledMarkdown>
```

Install it with `deltadown` and Marked 18:

```sh
npm install marked@18 deltadown @deltadown/react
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
| `children` | The complete text so far |
| `tokens` | Instead of `children`: the tokens of a stream that you keep yourself |
| `components` | Your components or element names in place of the plain elements, by element name |
| `tags` | Components for your own tags, by tag name |
| `pendingTags` | Draws a tag while its opening tag is still arriving, with `pending`. Off by default |
| `options` | The grammar, as for `createIncrementalLexer` |
| `highlight`, `languages`, `html`, `block` | See the next section |
| `token` | A function that draws any token at any depth your way. For `undefined`, it is drawn as usual |
| `parseIncompleteMarkdown` | Shows `**bold` as bold before the closing marks arrive. `true` by default |

All of them can be written in place. New objects with the same entries do not draw anything again.

## Extras

Each has an import of its own, so an application only loads what it uses. The packages in the second column are optional peer dependencies.

| Import | Needs | Use |
| --- | --- | --- |
| `@deltadown/react/ui` | | `StyledMarkdown`, with `styles.css` |
| `@deltadown/react/code` | `shiki` | `highlight={createHighlight({ themes, languages })}` |
| `@deltadown/react/mermaid` | `mermaid` | `languages={{ mermaid: Diagram }}` |
| `@deltadown/react/math` | `katex` | `components={{ math: Formula }}` with `options={{ math: true }}` |
| `@deltadown/react/html` | | `html={html}` draws the HTML in the text, without anything that can run |
| `@deltadown/react/plugins` | `unified`, `remark-parse`, `remark-gfm`, `remark-rehype`, `hast-util-to-jsx-runtime` | `block={createPlugins({ remarkPlugins, rehypePlugins, test })}` |

Footnotes need only `options={{ footnotes: true }}`.

## Tags

```tsx
<Markdown
  options={{ tags: { reference: { attributes: ['url'] } } }}
  tags={{
    stock: ({ text }) => <Quote ticker={text} />,
    reference: ({ attributes, done }) => done && <Source url={attributes.url} />,
  }}
>
  {answer}
</Markdown>
```

A component gets `name`, `text`, `attributes` and `done`. An opening tag that is only half there is not shown. With `pendingTags`, the component is drawn from the end of the name on, with `pending` and the attributes that are complete. Check addresses before you use them: they come from the model.

## Any other part

A component gets what is already drawn. `token` gets the content itself, at any depth. This turns links such as `[1](https://…)` into labels with the name of the site:

```tsx
const token: DrawToken = (token, draw) => {
  if (token.type !== 'link') return undefined; // drawn as usual
  const { text } = token as Tokens.Link;
  const href = decode((token as Tokens.Link).href); // from deltadown/view
  if (!/^\d+$/.test(text) || !href.startsWith('https://')) return undefined;
  return <a className="source" href={href}>{href.split('/')[2]}</a>;
};

<Markdown token={token}>{answer}</Markdown>
```

`draw(tokens)` draws the tokens inside, such as those of the cells of a table. `null` draws nothing. Addresses in a token are not checked yet, so check them. The [documentation](https://deltadown.dev/en/docs/react/#token) has an example that you can play.

## The end of the text

While `parseIncompleteMarkdown` is on, marks that can still become something else wait for the next character, and what is open is closed: bold, italic, strikethrough, code, links. Set it to `false` with the last update, so that an answer that really ends in `*` or `---` shows it.

## What it leaves out

- Links with a protocol other than `http`, `https`, `mailto` and `tel` are shown as text.
- Pictures are shown as their text until you pass an `img` component. The address of a picture can carry what the model knows to any server.
- HTML in the text is shown as text, except for `<br>`, until you pass `html`.

## Development

Run `pnpm install` and `pnpm run build` in the root of the repository first.

| Command | Purpose |
| --- | --- |
| `pnpm test` | Build and test, with every prefix of the samples |
| `pnpm run test:specs` | Compare the HTML for the CommonMark and GFM examples with Marked |
| `pnpm run typecheck` | TypeScript |

[MIT](LICENSE)
