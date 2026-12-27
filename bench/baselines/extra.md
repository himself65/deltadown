# Duya tokens and Keryx HTML

Run from the package root with Node 26.15.1.

```sh
npm ci --ignore-scripts
npm run build:lib
node bench/extra.mjs --check
node bench/extra.mjs
```

The [adapter](extra.mjs) pins SHA-256 digests for all three TypeScript files and both MIT notices. It verifies the originals in the ignored `bench/baselines/.extra/` cache on each run and downloads missing or changed files from the pinned commits. Both controls use the locked Marked 18.1.2 engine. The comparison covers these configurations only.

The [driver](../extra.mjs) reads the same cumulative strings at all 1,267 prefixes of the [15 documents](../../fixtures/cases.ts) as the [other snapshot comparisons](field.md). With `--check` it prints parity counts and exits before timing or replacing any results. A normal run also prints timing summaries and writes the environment, parity, samples and summaries to `results/extra.json`.

## Duya tokens

[Lexer at 5d456ba](https://github.com/lava-chen/duya/blob/5d456ba1f5983f5a1bd78ce616c1d1b574785d93/apps/cli/src/tui/extensions/builtin/markdown/lexer.ts) · [Terminal sanitizer](https://github.com/lava-chen/duya/blob/5d456ba1f5983f5a1bd78ce616c1d1b574785d93/apps/cli/src/tui/engine/text/sanitize.ts) · [MIT](https://github.com/lava-chen/duya/blob/5d456ba1f5983f5a1bd78ce616c1d1b574785d93/LICENSE) · [Declared Marked ^17.0.6](https://github.com/lava-chen/duya/blob/5d456ba1f5983f5a1bd78ce616c1d1b574785d93/apps/cli/package.json)

The adapter removes the `marked-cjk-friendly` import and plugin call for stock GFM and points the sanitizer import at its cached TypeScript file. Duya's terminal sanitization still runs on each update. Its lexer leaves at least two substantive blocks open, seeds the suffix lexer with prior definitions and can reparse the full source if the links change.

Each stream gets one `IncrementalMarkdownLexer`. Every call uses `update(source).tokens`, including the last prefix. An explicit finalization would force another full pass. The audit compares the complete graph with `marked.lexer(source)` by deep strict equality. Separate counts for array elements and `tokens.links` help diagnose mismatches. Duya's `full` counts every full update, including the first and any without a usable checkpoint. Its `references` counts updates where a change in definitions triggered a full pass.

## Keryx HTML

[Renderer at 0b7db36](https://github.com/MrCipherSmith/keryx/blob/0b7db36d94a4a5556d46997110c22a5f6c87f9b3/apps/desktop/src/components/markdownStream.ts) · [MIT](https://github.com/MrCipherSmith/keryx/blob/0b7db36d94a4a5556d46997110c22a5f6c87f9b3/LICENSE) · [Declared Marked ^18.2.1](https://github.com/MrCipherSmith/keryx/blob/0b7db36d94a4a5556d46997110c22a5f6c87f9b3/apps/desktop/package.json)

Node loads the unmodified Keryx module. One `emptyCache()` belongs to each stream. The caller supplies `marked.parser` to `renderStreaming`, accumulates only newly committed HTML fragments and returns that prefix plus the current tail. An epoch change clears the accumulated string. The audit checks every complete string against `marked.parse(source)`.

The audit found 1,174 matching prefixes. In `late-defs`, a new definition should turn the earlier `[key][map]` into a link. Keryx keeps the committed text at zero-based updates 71–72. In `transfer-guide`, the earlier definition for `[guide]` leaves the active window and the link becomes literal text at update 3. Updates 3–93 differ. The driver records the mismatch indices and omits ratios for both documents.

## Timing

The token pair compares Duya with `stream.update(source)`. The HTML pair compares Keryx with `new Marked(stream.extension)` parsing each source. Each pair alternates order through four warmups and twelve measured rounds. Each sample starts with a fresh stream outside timing. The timed loop consumes token counts or the UTF-8 byte length of every complete HTML string. Natural GC and string assembly are included. Setup, the parity audit, HTML sanitization, DOM updates and transport are excluded.

All times are in milliseconds. Raw samples contain wall time, process CPU, individual write latencies and the sum consumed. Summaries report median wall and CPU times per stream and the pooled nearest-rank write p95. Only a document with equal output at every prefix receives a speedup and win count. The speedup is the median of paired control wall time divided by this library's wall time. A value below one favors the control.
