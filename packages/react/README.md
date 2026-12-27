# @deltadown/react

Draws Markdown that is still arriving. What did not change is not drawn again.

```tsx
import { Markdown } from '@deltadown/react';

<Markdown>{answer}</Markdown>
```

Give it the complete text so far with every update. It finds the new part itself, reads it with [deltadown](../../README.md) and keeps every element whose text did not change. The output is plain elements: no wrapper, no classes of its own, no styles.

With styles, buttons, line numbers and a check before a link opens:

```tsx
import { StyledMarkdown } from '@deltadown/react/ui';
import '@deltadown/react/styles.css';

<StyledMarkdown streaming={streaming}>{answer}</StyledMarkdown>
```

There is no npm release yet. Build both archives in this repository and install them with Marked 18.1.2.

```sh
npm ci && npm run test:package -- ./artifacts   # deltadown
cd packages/react
npm ci && npm pack                              # @deltadown/react
```

## Props

| Prop | What it does |
| --- | --- |
| `children` | The complete text so far |
| `tokens` | Instead of `children`: the tokens of a stream that you keep yourself |
| `components` | Your components or element names in place of the plain elements, by element name |
| `tags` | Components for your own tags, by tag name |
| `options` | The grammar, as for `createIncrementalLexer` |
| `highlight`, `languages`, `html`, `block` | See the next section |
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

A component gets `name`, `text`, `attributes` and `done`. An opening tag that is only half there is not shown. Check addresses before you use them: they come from the model.

## The end of the text

While `parseIncompleteMarkdown` is on, marks that can still become something else wait for the next character, and what is open is closed: bold, italic, strikethrough, code, links. Set it to `false` with the last update, so that an answer that really ends in `*` or `---` shows it.

## What it leaves out

- Links with a protocol other than `http`, `https`, `mailto` and `tel` are shown as text.
- Pictures are shown as their text until you pass an `img` component. The address of a picture can carry what the model knows to any server.
- HTML in the text is shown as text, except for `<br>`, until you pass `html`.

## Development

It has a `package.json` and a lockfile of its own. Run `npm run build:lib` in the root of the repository first, then `npm install` here.

| Command | Purpose |
| --- | --- |
| `npm test` | Build and test, with every prefix of the samples |
| `npm run test:specs` | Compare the HTML for the CommonMark and GFM examples with Marked |
| `npm run typecheck` | TypeScript |

[MIT](../../LICENSE)
