# deltadown

Fast streaming Markdown for AI chat. Write each new piece of an answer, and get the [Marked](https://marked.js.org) tokens of the whole text so far, without reading it all again.

```sh
npm install marked@18 deltadown
```

Create one stream per message. Use `write(chunk)` for appended text and `update(fullText)` when earlier text can change. Marked 18.4.3 and 18.4.4 enable incremental parsing in this build. Other Marked 18 versions use full lexing, and a message on the console says so in development. Check `stream.incremental` in your application bundle.

```ts
import { createIncrementalLexer } from 'deltadown';

const stream = createIncrementalLexer();

stream.write('Read **care');
const tokens = stream.write('fully**.');
// The same as marked.lexer('Read **carefully**.')
```

For HTML, add the extension of a stream to Marked and pass the complete text so far.

```ts
import { createIncrementalLexer } from 'deltadown';
import { Marked } from 'marked';

const stream = createIncrementalLexer();
const parser = new Marked(stream.extension);

const html = parser.parse('Read **carefully**.');
```

As with Marked itself, sanitize the HTML before you show it. To draw an answer, use [`@deltadown/react`](https://www.npmjs.com/package/@deltadown/react), [`@deltadown/react-native`](https://www.npmjs.com/package/@deltadown/react-native), [`@deltadown/dom`](https://www.npmjs.com/package/@deltadown/dom) for vanilla JavaScript, or the packages for Vue, Svelte, Solid and Angular.

[Documentation](https://deltadown.dev/en/docs/) · [Benchmarks](https://deltadown.dev/en/docs/benchmarks/) · [简体中文](https://deltadown.dev/zh/)

[MIT](https://github.com/himself65/deltadown/blob/main/LICENSE) © 2026 Alex Yang
