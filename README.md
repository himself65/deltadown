<div align="center">

<img src=".github/logo.svg" alt="deltadown logo" width="112" height="112">

# deltadown

**Fast streaming Markdown for AI chat.**

Parse and draw an answer while the model is still writing it.<br>
Each update handles what is new, not the whole text again.

[![npm](https://img.shields.io/npm/v/deltadown)](https://www.npmjs.com/package/deltadown)
[![MIT license](https://img.shields.io/npm/l/deltadown)](LICENSE)

[Quick start](https://deltadown.dev/en/docs/quick-start/) · [Documentation](#documentation) · [Benchmarks](#benchmarks) · [简体中文](README.zh-CN.md)

</div>

## Why deltadown

- **Fast to the last word.** 8 to 150 times faster than Streamdown in [our benchmarks](#benchmarks). Long tables and lists gain the most.
- **The same result as Marked.** After every write, the tokens equal those of [Marked](https://marked.js.org) for the whole text so far.
- **Ready for React.** Use plain elements with your own styles, or a finished look with copy buttons, line numbers and link checks.
- **Works without React too.** There are packages for React Native, vanilla JavaScript, Vue, Svelte, Solid and Angular. Or get tokens or an HTML string.
- **Made for model output.** Unfinished `**bold` already shows as bold. Tags from your prompt, such as `<stock>`, become your components.

## Install

For React:

```sh
npm install marked@18 deltadown @deltadown/react
```

For another framework, replace `@deltadown/react`:

| Framework | Package |
| --- | --- |
| React Native | `@deltadown/react-native` |
| Vanilla JavaScript | `@deltadown/dom` |
| Vue 3.5 | `@deltadown/vue` |
| Svelte 5 | `@deltadown/svelte` |
| Solid 2 | `@deltadown/solid` |
| Angular 22 | `@deltadown/angular` |
| Preact | `@deltadown/react`, with `preact/compat` |

For tokens or HTML, `deltadown` alone is enough.

Marked 18.4.3 and 18.4.4 enable incremental parsing. Other Marked 18 releases reparse the full text for compatibility, with a warning in development. Check `createIncrementalLexer().incremental` in your bundle.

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

To use your own styles, take `Markdown` from `@deltadown/react`. It draws plain elements. [Code colors, diagrams and formulas](https://deltadown.dev/en/docs/extras/) load only if you add them.

### Vanilla JavaScript

```js
import { createMarkdown } from '@deltadown/dom';

const answer = createMarkdown(document.querySelector('#answer'));

for await (const chunk of stream) answer.write(chunk);
answer.end();
```

[Vue, Svelte, Solid, Angular and Preact](https://deltadown.dev/en/docs/frameworks/) are just as short.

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

As with Marked itself, [sanitize the HTML](https://deltadown.dev/en/docs/html/) before you show it.

## Benchmarks

### Streaming parser

Across six synthetic AI answer replays, the parser took **19.4–32.6% less time** than the previous baseline. The comparison covers JavaScriptCore, Hermes, V8, WebKit and Firefox. The [per-engine report](packages/deltadown/results/streaming-engines.md) includes slower writes, memory allocation and reproduction steps. It measures token generation with Marked 18.4.4.

### React and DOM updates

The time for all updates of one answer, added up, from the text to the DOM. Lower is better.

| Text | deltadown | Streamdown | |
| --- | ---: | ---: | ---: |
| An answer | **7.3 ms** | 63.5 ms | 8× faster |
| A list of 100 items | **9.1 ms** | 1,016.9 ms | 100× faster |
| A table of 100 rows | **11.7 ms** | 2,385.4 ms | 150× faster |
| A code block of 200 lines | **14.0 ms** | 248.6 ms | 15× faster |
| One long paragraph | **1.6 ms** | 42.4 ms | 25× faster |

`StyledMarkdown` and Streamdown 2.8.4, both with buttons and line numbers. Steps of 24 characters, React 19.3.1, Chromium, Apple M5 Max. Factors are rounded down, with 5% to spare for differences between runs. Layout and paint are not included.

The [benchmark page](https://deltadown.dev/en/docs/benchmarks/) explains the method and names the cases where other libraries are faster. The [scripts and results](bench/website) are in this repository.

## Documentation

| You want to | Read |
| --- | --- |
| Show a first answer | [Quick start](https://deltadown.dev/en/docs/quick-start/) |
| Learn the rules that all packages share | [Core concepts](https://deltadown.dev/en/docs/concepts/) |
| Connect a model SDK to the page | [Streaming an answer](https://deltadown.dev/en/docs/streaming/) |
| Use your own React components | [React](https://deltadown.dev/en/docs/react/) |
| Show an answer in React Native | [React Native](https://deltadown.dev/en/docs/react-native/) |
| Use vanilla JavaScript, Vue, Svelte, Solid, Angular or Preact | [Other frameworks](https://deltadown.dev/en/docs/frameworks/) |
| Change the finished look | [Styles and buttons](https://deltadown.dev/en/docs/ui/) |
| Turn tags from your prompt into components | [Your own tags](https://deltadown.dev/en/docs/tags/) |
| Fix bold text and links in Chinese, Japanese or Korean | [Chinese, Japanese and Korean](https://deltadown.dev/en/docs/cjk/) |
| Replace Streamdown | [Coming from Streamdown](https://deltadown.dev/en/docs/streamdown/) |
| Let a coding agent do the work | [For coding agents](https://deltadown.dev/en/docs/agents/) |
| Look up a function or an option | [Lexer](https://deltadown.dev/en/docs/reference/lexer/) · [Options](https://deltadown.dev/en/docs/reference/options/) · [Tokens](https://deltadown.dev/en/docs/reference/tokens/) · [React](https://deltadown.dev/en/docs/reference/react/) |
| Handle links, pictures, HTML and long text from a model | [Security](https://deltadown.dev/en/docs/security/) |
| Check the syntax, browsers and versions | [Limits](https://deltadown.dev/en/docs/limits/) |

## License

[MIT](LICENSE) © 2026 Alex Yang
