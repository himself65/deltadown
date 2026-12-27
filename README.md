# deltadown

Stream Markdown into [Marked](https://marked.js.org) without starting from the first character on every update. Each write returns the **complete token list so far**. Reuse stable blocks, completed table rows, list items and simple inline spans while the last part is still changing.

**Default prefix contract.** After each successful write, tokens and `links` must deep-equal stock Marked 18.1.2 on the complete input so far. With the stock HTML integration the string must match `marked.parse` exactly.

[中文](README.zh-CN.md) · [Demo](#try-it) · [Measurements](BENCHMARK.md) · [Proofs](proofs/README.md) · [Agent guide](AGENTS.md)

## Give your coding agent one sentence

```text
Speed up streaming Markdown in this project by following https://github.com/himself65/deltadown to install and integrate the library, verify every prefix against Marked, and report before-and-after timings.
```

## Try it

**Experimental.** This private preview uses stock GFM in Marked 18.1.2. There is no npm release yet. With repository access and Node 22.18+, clone and run the demo.

```sh
git clone https://github.com/himself65/deltadown.git
cd deltadown
npm ci
npm run dev
```

Choose a sample or paste your own Markdown. Switch between token output and HTML. Drag the replay slider to inspect a single write. Input stays in your browser. The demo reports your machine's timings and checks output at every prefix.

To try the package in another project, build a tested archive in this checkout.

```sh
npm run test:package -- ./artifacts
```

Install the archive from your consumer project using its actual path. Check compatibility before changing an existing Marked version.

```sh
npm install marked@18.1.2 /path/to/deltadown/artifacts/deltadown-0.0.0.tgz
```

## Pick one integration

**Receiving chunks?** Write only the new text. Use one instance per message.

```ts
import { createIncrementalLexer } from 'deltadown';

const stream = createIncrementalLexer();
stream.write('Read **care');
const tokens = stream.write('fully**.');
// Equivalent to marked.lexer('Read **carefully**.'), including tokens.links
```

**Drawing with React?** [`@deltadown/react`](packages/react/README.md) takes the complete text so far and draws only what changed. It also has a component with styles and buttons, and optional code colors, diagrams, formulas and HTML.

```tsx
import { Markdown } from '@deltadown/react';

<Markdown>{answer}</Markdown>
```

**Already rendering HTML with Marked?** Supply full prefixes to a dedicated parser.

```ts
import { Marked } from 'marked';
import { createIncrementalLexer } from 'deltadown';

const stream = createIncrementalLexer();
const parser = new Marked(stream.extension);
parser.parse('Read **care');
const html = parser.parse('Read **carefully**.');
```

The [provideLexer hook](https://marked.js.org/using_pro#hooks) runs through `parse()`. Direct `parser.lexer()` bypasses it and can disable subsequent reuse. The stock HTML path can reuse rendered blocks, table rows, list items, inline spans and escaped code. Each call returns a full string. Sanitize untrusted HTML before displaying it.

| Call | What to pass | What you get |
| --- | --- | --- |
| `write(chunk)` | Newly arrived text | Complete token snapshot, including unfinished syntax |
| `update(source)` | Entire source so far | Same snapshot contract. A tail edit can keep settled blocks |
| `end()` | Nothing | Latest snapshot, with no extra pass |
| `reset()` | Nothing | Clears text, cached tokens and counters |
| `stats` | Read the property | Work counters, including full passes, rows and direct inline scans |

Treat returned objects as immutable. Unchanged children may retain their identity across writes. Formatted cells with the same text and alignment can share a cell object even within one row. Use the row and column to identify a cell in the UI. Holding every old snapshot can consume quadratic space. Keep the latest one unless your UI needs history.

If lexing throws, the stream has already received that chunk. Send the next chunk, call `write('')`, or repeat the full input with `update` to retry. Re-sending the failed chunk with `write` would duplicate it. An append failure leaves the previous successful snapshot available through `end()`. A failed replacement leaves an empty snapshot. The next write retries the complete replacement. Deeply nested input can keep failing until a later update changes its interpretation.

`stats.full` counts block lexer calls on the entire normalized input. `stats.rebindings` counts recoveries that reused a stable prefix and checked earlier references. `stats.plainJobs` and `stats.spanJobs` count literal and formatted inline jobs that skipped general tokenization inside blocks. Local scans, suffix lexing and inline work still take time when `full` is zero.

## Literal inline tags (preview)

Declare literal inline tags by name. Names match `[A-Za-z][A-Za-z0-9_-]*` and are case-insensitive. Tokens retain the configured spelling. Block HTML names such as `section` and `script` are reserved. List any attributes to keep in `attributes`. Pipes inside a complete tag stay in the same GFM table cell. Use the same options for the one-shot reader.

```ts
import { Marked } from 'marked';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';

const options = { tags: { stock: {}, reference: { attributes: ['url', 'href'] } } };
const stream = createIncrementalLexer(options);
const full = new Marked(createMarkdownExtension(options));

stream.write('See <stock>EX');
const tokens = stream.write('M</stock>.');
const expected = full.lexer('See <stock>EXM</stock>.');
```

Use `isTag(token)` to read `name`, `attributes`, `text`, `raw` and `done`. In prose, an open tag has `done: false`. The payload stays literal, including Markdown delimiters. Code examples keep the original markup. The default HTML renderer escapes the payload and emits no attributes. Validate URLs before using them.

A complete tag is one literal span inside emphasis, strikethrough and link labels. Use `isPendingTag(token)` to identify a partial opener. Streaming views can hide this separate text token until the next update. A partial closing delimiter stays in `raw` and out of `text`. If the block ends before the tag closes, normal inline Markdown takes over. One trailing newline keeps a paragraph or list item writable. A heading or table row ends at the first newline. Markdown code and comments keep their original text. Inline HTML `<code>` allows tags.

In an ordinary one-line paragraph, a closed tag can be reused by identity. A literal body can grow without calling the lexer again. A new block, ambiguous opener or competing Markdown delimiter can still require a replay. Quotes and list items keep the finished blocks inside them, whatever those are. A paragraph of several lines keeps its finished parts while a tag or link arrives at the end. Marked reads the whole container again after a quoted line that is indented, contains a tab or lacks its `>`, after an item line that contains a tab or is indented too little, in a task of several lines, in an item that follows a task or an `<a` tag, and after raw HTML in a paragraph of several lines. In tables, complete rows remain reusable while a tag changes in the active row.

Compare each prefix against `full.lexer(source)` with the same options. For HTML, compare `new Marked(stream.extension).parse(source)` with `full.parse(source)`. Use a dedicated stream for each integration. Third-party extensions on the host parser still use its own grammar.

## Optional inline rules

Pass any subset to `createIncrementalLexer` and `createMarkdownExtension`. You can combine these rules with `tags`.

```ts
const options = {
  cjkEmphasis: true,
  singleTilde: false,
  cjkUrlBoundary: true,
};
```

- `cjkEmphasis` uses `marked-cjk-friendly` 0.1.3 for emphasis and strikethrough next to East Asian text.
- With `singleTilde: false`, `5~6, 7~8` remains literal and `~~old~~` still works.
- `cjkUrlBoundary` ends a bare URL before full-width punctuation such as `，`. Explicit links and angle autolinks keep their destinations.

When an upstream formatter can revise earlier text, call `stream.update(formattedSource)` after each chunk. A tail replacement can reuse earlier blocks when the new text still proves the boundary. For example, a code fence can replace a placeholder after a blank line. An uncertain boundary, active reference recovery, a saved link dictionary or CR in the previous source triggers a fresh parse and resets the counters. Match the complete configured grammar before comparing latency.

## Worst-case behavior in streaming UIs

Let N be the number of UTF-16 units in the complete prefix after normalizing CRLF and CR to LF. Each write sends at most **2N units to the block entry point** `Lexer.lex`, measured by the increase in `stats.lexUnits`. A rejected speculative suffix leaves room for one final fallback. Run `npm run test:bound` to check the accounting.

This bounds block input only. Table probes, tab expansion, recursive inline work, snapshot copying, HTML generation and rendering add separate costs. Nested emphasis can process the same text several times. Repeated writes can still do quadratic cumulative work. An independent review reported about 4.1 seconds for one stock Marked parse of roughly 28 KB of repeated `**a *b ` on one machine. Thousands of nested quotes can exhaust the call stack.

Coalesce arriving chunks once per frame. For long or untrusted replies, parse in a worker, consider input and nesting limits, and keep the original text available for recovery.

## Where it helps

The measurements below describe [P7](https://github.com/himself65/deltadown/tree/d854db2ec79c30f193406b3b11f487429763cd85). Subsequent optimizations are under review.

A long, growing table is a good fit. A late reference can change earlier paragraphs, and ambiguous syntax may force a full pass. Custom tokenizers, renderers and token-consuming hooks use stock Marked. Measure the path your application uses.

[Node measurements](results/README.md) compare the same chunk sequence and consume the full UTF-8 output on every write. These are median paired speedups across 12 rounds on synthetic inputs. They exclude UI layout and painting.

| Full HTML output | vs [P1](https://github.com/himself65/deltadown/tree/bc84fdff0a9c0bed57b880753447e4c622f13448) | vs stock Marked |
| --- | ---: | ---: |
| 500-row table | 1.05× | 23.22× |
| Dense multilingual markup | 1.00× | 12.85× |
| Long nested list | 0.82× | 10.36× |
| Long code fence | 1.09× | 4.37× |
| Mixed GFM | 1.26× | 12.67× |
| Long plain text | 0.99× | 16.23× |
| Short reply with nested lists | 1.78× | 4.49× |

Returning complete tokens for mixed GFM measured **1.99×** vs VectoJS main. Paired medians across six processes ranged from 1.75–2.15×. Write p95 was 24.08 µs for this build and 22.83 µs for VectoJS.

Across three chunk sizes this build had lower paired wall medians on 56/57 eligible schedules for [19 regression READMEs](results/unseen.md) and 39/42 for [14 other documents](results/other-docs.md) first tested after freezing the implementation. See [regressions against P6](results/phase.md), [reproduction steps](BENCHMARK.md#mixed-markdown) and [other output contracts](results/grammars.md).

## Development

| Command | Purpose |
| --- | --- |
| `npm run build` | Bundle the ESM library and declarations into `dist/` and the React demo into `demo/dist/` |
| `npm test` | Build the library, run Vitest and compare adversarial streams with Marked |
| `npm run check` | Lint, typecheck, test and exercise the production demo in Chromium |
| `npm run test:proofs` | Build Lean proofs, audit theorem dependencies and compare executable models with the package |
| `npm run test:package` | Pack and test the actual archive in a fresh TypeScript consumer |

Install Chromium once with `npx playwright install chromium`. Lean checks need [elan](https://github.com/leanprover/elan) and use the pinned toolchain. See [the project map](AGENTS.md), [static hosting instructions](demo/README.md) and [release policy](RELEASING.md).

[MIT](LICENSE) © 2026 Alex Yang (himself65).
