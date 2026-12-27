<div align="center">

<img src=".github/logo.svg" alt="deltadown logo" width="112" height="112">

# deltadown

**Fast streaming Markdown for AI chat.**

Parse and draw an answer while the model is still writing it.<br>
Each update handles what is new, not the whole text again.

[![npm](https://img.shields.io/npm/v/deltadown)](https://www.npmjs.com/package/deltadown)
[![MIT license](https://img.shields.io/npm/l/deltadown)](LICENSE)

[Quick start](apps/website/content/docs/quick-start.mdx) · [Documentation](#documentation) · [Benchmarks](#benchmarks) · [简体中文](README.zh-CN.md)

</div>

## Why deltadown

- **Fast to the last word.** 8 to 150 times faster than Streamdown in [our benchmarks](#benchmarks). Long tables and lists gain the most.
- **The same result as Marked.** After every write, the tokens equal those of [Marked](https://marked.js.org) for the whole text so far.
- **Ready for React.** Use plain elements with your own styles, or a finished look with copy buttons, line numbers and link checks.
- **Works without React too.** There are packages for vanilla JavaScript, Vue, Svelte, Solid and Angular. Or get tokens or an HTML string.
- **Made for model output.** Unfinished `**bold` already shows as bold. Tags from your prompt, such as `<stock>`, become your components.

## Install

For React:

```sh
npm install --save-exact marked@18.1.2 deltadown @deltadown/react
```

For another framework, replace `@deltadown/react`:

| Framework | Package |
| --- | --- |
| Vanilla JavaScript | `@deltadown/dom` |
| Vue 3.5 | `@deltadown/vue` |
| Svelte 5 | `@deltadown/svelte` |
| Solid 2 | `@deltadown/solid` |
| Angular 22 | `@deltadown/angular` |
| Preact | `@deltadown/react`, with `preact/compat` |

For tokens or HTML, `deltadown` alone is enough.

Marked has to be exactly 18.1.2.

## Use it

### React

Pass the complete text so far with every update.

```tsx
import { StyledMarkdown } from '@deltadown/react/ui';
import '@deltadown/react/styles.css';

export function Answer({ text, streaming }: { text: string; streaming: boolean }) {
  return <StyledMarkdown streaming={streaming}>{text}</StyledMarkdown>;
}
```

To use your own styles, take `Markdown` from `@deltadown/react`. It draws plain elements. [Code colors, diagrams and formulas](apps/website/content/docs/extras.mdx) load only if you add them.

### Vanilla JavaScript

```js
import { createMarkdown } from '@deltadown/dom';

const answer = createMarkdown(document.querySelector('#answer'));

for await (const chunk of stream) answer.write(chunk);
answer.end();
```

[Vue, Svelte, Solid, Angular and Preact](apps/website/content/docs/frameworks.mdx) are just as short.

### Tokens

Create one stream for each message and write only the new text.

```ts
import { createIncrementalLexer } from 'deltadown';

const stream = createIncrementalLexer();

stream.write('Read **care');
const tokens = stream.write('fully**.');
// The same as marked.lexer('Read **carefully**.')
```

### HTML

Already using Marked? Add the extension of a stream and keep passing the complete text so far.

```ts
import { createIncrementalLexer } from 'deltadown';
import { Marked } from 'marked';

const stream = createIncrementalLexer();
const parser = new Marked(stream.extension);

parser.parse('Read **care');
const html = parser.parse('Read **carefully**.');
```

As with Marked itself, [sanitize the HTML](apps/website/content/docs/html.mdx) before you show it.

## Benchmarks

The time for all updates of one answer, added up, from the text to the DOM. Lower is better.

| Text | deltadown | Streamdown | |
| --- | ---: | ---: | ---: |
| An answer | **7.2 ms** | 63.1 ms | 8× faster |
| A list of 100 items | **9.5 ms** | 981.9 ms | 100× faster |
| A table of 100 rows | **11.7 ms** | 2,240.4 ms | 150× faster |
| A code block of 200 lines | **14.0 ms** | 241.0 ms | 15× faster |
| One long paragraph | **1.6 ms** | 43.2 ms | 25× faster |

`StyledMarkdown` and Streamdown 2.8.4, both with buttons and line numbers. Steps of 24 characters, React 19.3.1, Chromium, Apple M5 Max. Factors are rounded down. Layout and paint are not included.

The [benchmark page](apps/website/content/docs/benchmarks.mdx) explains the method and names the cases where other libraries are faster. The [scripts and results](bench/website) are in this repository.

## Documentation

| You want to | Read |
| --- | --- |
| Show a first answer | [Quick start](apps/website/content/docs/quick-start.mdx) |
| Connect a model SDK to the page | [Streaming an answer](apps/website/content/docs/streaming.mdx) |
| Use your own React components | [React](apps/website/content/docs/react.mdx) |
| Use vanilla JavaScript, Vue, Svelte, Solid, Angular or Preact | [Other frameworks](apps/website/content/docs/frameworks.mdx) |
| Change the finished look | [Styles and buttons](apps/website/content/docs/ui.mdx) |
| Turn tags from your prompt into components | [Your own tags](apps/website/content/docs/tags.mdx) |
| Fix bold text and links in Chinese, Japanese or Korean | [Chinese, Japanese and Korean](apps/website/content/docs/cjk.mdx) |
| Replace Streamdown | [Coming from Streamdown](apps/website/content/docs/streamdown.mdx) |
| Let a coding agent do the work | [For coding agents](apps/website/content/docs/agents.mdx) |
| Look up a function or an option | [Lexer](apps/website/content/docs/reference/lexer.mdx) · [Options](apps/website/content/docs/reference/options.mdx) · [Tokens](apps/website/content/docs/reference/tokens.mdx) · [React](apps/website/content/docs/reference/react.mdx) |
| Check the syntax, browsers and long or untrusted text | [Limits](apps/website/content/docs/limits.mdx) |

## License

[MIT](LICENSE) © 2026 Alex Yang
