# Full-source controls for HTML and tokens

Run from the package root with Node 26.15.1. This driver is independent of the [ten-arm benchmark](../../BENCHMARK.md).

```sh
npm ci --ignore-scripts
npm run build:lib
node bench/field.mjs --check
node bench/field.mjs
```

Both commands verify the pinned sources and MIT notices, downloading missing or changed files into the ignored `bench/baselines/.field/` cache. The [adapter](field.mjs) pins SHA-256 hashes. The first command with `--check` prints parity counts without timing or replacing results. The [full driver](../field.mjs) also records the environment, parity counts, per-round samples and summaries in `results/field.json`.

## HTML

[Lovia 63a25b3](https://github.com/cymoo/lovia/blob/63a25b343cf88551126e36224100d3207dd269c8/lovia/web/static/js/chat/stream-blocks.js) · [MIT](https://github.com/cymoo/lovia/blob/63a25b343cf88551126e36224100d3207dd269c8/LICENSE) · [bundled Marked 4.3.0](https://github.com/cymoo/lovia/blob/63a25b343cf88551126e36224100d3207dd269c8/lovia/web/static/vendor/marked.min.js)

For the shared Marked 18.1.2 engine, the adapter imports `marked` in place of the browser global and removes the assignment to `tailParser.slugger.seen`. Marked 18 no longer has that heading slugger. The caller accumulates newly committed HTML from `BlockStream.flush(source)`, appends the current tail and returns one complete string. A fallback clears the accumulated HTML and runs stock `marked.parse(source)` as part of that update. The comparison uses `new Marked(stream.extension).parse(source)` and requires byte-identical HTML at every prefix for a timing ratio.

## Tokens

[OpenTUI d3da531](https://github.com/anomalyco/opentui/blob/d3da531732cfafbcfe4a2545724f1186aef4aeb3/packages/core/src/renderables/markdown-parser.ts) · [MIT](https://github.com/anomalyco/opentui/blob/d3da531732cfafbcfe4a2545724f1186aef4aeb3/LICENSE) · [declared Marked 17.0.1](https://github.com/anomalyco/opentui/blob/d3da531732cfafbcfe4a2545724f1186aef4aeb3/packages/core/package.json)

This is the revision immediately before [the native engine replaced the Marked parser](https://github.com/anomalyco/opentui/commit/91b940352d4c80a8c4cba3d9fc5c6f22bb2f7a56). Node loads the TypeScript file unchanged against Marked 18.1.2. Starting with null state, each call to `parseMarkdownIncremental(source, state, 2)` returns the next state. Compare its raw `tokens` with `stream.update(source)`.

The audit counts exact snapshots, array elements alone, and `tokens.links` separately. Two diagnostics compare the stable-prefix dictionary with the full dictionary after normalizing its prototype, and the result of rendering the raw array with stock Marked. Neither diagnostic changes the token output or enters timing. A missing links dictionary disqualifies a token timing ratio even when every array element matches.

## Svelte Markdown windowing with stock Marked

[Svelte Markdown 87635bf](https://github.com/humanspeak/svelte-markdown/blob/87635bfc673f561a4f3a75ad09318d75bf28f63b/src/lib/utils/incremental-parser.ts) · [MIT](https://github.com/humanspeak/svelte-markdown/blob/87635bfc673f561a4f3a75ad09318d75bf28f63b/LICENSE) · [declared Marked ~18.4.0](https://github.com/humanspeak/svelte-markdown/blob/87635bfc673f561a4f3a75ad09318d75bf28f63b/package.json)

The adapter runs the original incremental parser, tail windows and token reuse with a stock Marked 18.1.2 lexer. A Node import map supplies the block lexer in place of `lexAndClean`, preserving the supplied link definitions. It extracts the three boundary predicates and constants from lines 26–58 and 470–537 of the pinned cleanup file. This excludes Svelte components, HTML expansion and application cleanup. Timings describe a common-engine control only.

The token track uses `parser.update(source).tokens`. A separate HTML track uses `marked.parser(tokens)` on the same updates, including its rendering time. Each track requires its own exact comparisons. A window can drop the array's links dictionary while preserving every HTML byte.

## Measurement

Each of the 15 synthetic documents uses its original chunk boundaries. Both sides receive identical, precomputed full prefixes. For each pair, four warmups precede twelve measured rounds. The incremental implementation runs first in even rounds, starting at zero. A fresh stream is created for each sample outside timing. The timed loop consumes every HTML string with UTF-8 `Buffer.byteLength` or reads each token array's length. It includes natural GC and excludes the audit, DOM, sanitization, UI and transport.

Raw `wall`, process `cpu` and per-update `writes` are milliseconds. Summaries give median stream wall and CPU times and pooled nearest-rank p95 write latency. For equivalent output on a document, `pairedSpeedup` is the median of control wall time divided by incremental wall time in each round. Values below one mean the control was faster. `incrementalWins` counts the rounds above one. Results cover the pinned common-engine configurations only.
