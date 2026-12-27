# deltadown

Fast streaming Markdown for AI chat. Write each new piece of an answer, and get the [Marked](https://marked.js.org) tokens of the whole text so far, without reading it all again.

```sh
npm install --save-exact marked@18.1.2 deltadown
```

Create one stream for each message and write only the new text.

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

As with Marked itself, sanitize the HTML before you show it. To draw an answer, use [`@deltadown/react`](https://www.npmjs.com/package/@deltadown/react), [`@deltadown/dom`](https://www.npmjs.com/package/@deltadown/dom) for vanilla JavaScript, or the packages for Vue, Svelte, Solid and Angular.

[Documentation](https://github.com/himself65/deltadown#documentation) · [Benchmarks](https://github.com/himself65/deltadown#benchmarks) · [简体中文](https://github.com/himself65/deltadown/blob/main/README.zh-CN.md)

[MIT](https://github.com/himself65/deltadown/blob/main/LICENSE) © 2026 Alex Yang
