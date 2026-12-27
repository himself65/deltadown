# Iris token snapshots

[Upstream lexer](https://github.com/Ljh0107-L/Iris/blob/3b6111488f477b5326999a6a0f02b469ad59ce4d/app/renderer/src/markdown-blocks.js#L16-L121) · [Upstream row reuse tests](https://github.com/Ljh0107-L/Iris/blob/3b6111488f477b5326999a6a0f02b469ad59ce4d/tests/unit/markdown-stream.test.mjs#L11-L48) · [Dependency](https://github.com/Ljh0107-L/Iris/blob/3b6111488f477b5326999a6a0f02b469ad59ce4d/package.json) · [MIT](https://github.com/Ljh0107-L/Iris/blob/3b6111488f477b5326999a6a0f02b469ad59ce4d/LICENSE)

From the package root with Node 26.15.1, run

```sh
npm ci --ignore-scripts
npm run build:lib
node bench/iris.mjs --check
node bench/iris.mjs
node bench/iris.mjs --report
```

The [driver](../iris.mjs) uses all [synthetic documents and their original chunk boundaries](../../fixtures/cases.ts). The check prints parity, lexer calls and reference reuse without timing or writing results. Pass an ID after `--check` to check one document. The full run writes [samples](../../results/iris.json) and [a summary](../../results/iris.md). The report command checks the recorded bundle and input fingerprints, upstream revision, parity and totals before regenerating the summary with the stored timing data.

## What runs

The [adapter](iris.mjs) verifies the source and MIT notice against pinned SHA-256 digests. It fetches missing or changed files from commit `3b6111488f477b5326999a6a0f02b469ad59ce4d` into the ignored `bench/baselines/.iris/` directory. Node imports the original ES module unchanged. The application declares Marked `^15.0.12`. This is a port of its lexer workload to the same stock Marked 18.1.2 used by the other arm. The application’s math and tilde extensions, UI, highlighting and DOM updates are outside this comparison.

Iris already implements lexer-level reuse of completed rows in a growing table. Its `growRows` can also reuse items in simple lists. The table path replays the original header and the open line plus the delta, preserving older row objects. It needs at least two rows and declines cases such as a nonempty link context, inline images in the table or HTML. Its ordinary block path can reopen the final two blocks or parse the whole message.

Each stream starts with a fresh Marked instance and no previous state. On every update the adapter calls `markdownBlocks(parser, fullSource, previous, false)`. Supplying the previous state enables incremental parsing. The final flag suppresses the extra UI field Iris otherwise adds to open code tokens. Both arms receive the same entire source so far.

Iris returns block groups and skips top-level space tokens. For a single group covering the normalized source the adapter returns its token list directly. Otherwise it flattens the groups, adds a `space` token for each gap made only of spaces, tabs or newlines, and takes the last group’s links map. Offsets and gap text come from the normalized source returned by Iris. A document with no groups gets an empty null-prototype links map. The adapter never re-lexes text, resolves links, repairs non-whitespace gaps or uses expected tokens to construct the result. Timing includes the conversion.

## Eligibility and diagnostics

For each prefix the audit checks the entire token graph including `links` against `marked.lexer(source)` with deep strict equality. It checks saved snapshots a second time after the last update. It also compares stock `marked.parser(tokens)` against `marked.parse(source)` at each write. A local mismatch aborts the run. A mismatch in the Iris arm excludes that entire document from timing. The JSON gives zero-based mismatch indices. The summary uses one-based write numbers. The HTML check is untimed and makes no claim about either application’s rendering speed.

For adjacent exact snapshots the audit counts equal non-space blocks at matching indices and equal body rows at matching indices inside tables whose raw source changed. For each arm it counts how often those objects also retain reference identity. One unchanged row can contribute on many updates. Equality uses the independently lexed reference snapshots.

During the audit only, a per-instance Lexer subclass counts Iris calls to `lex`, the UTF-16 units passed to those calls and calls equal to the full normalized source. Full calls include first reads and ordinary restarts. These are separate from the library’s `fallback` counter for reference recovery. The library’s `lexUnits` counts block lexer input. Neither unit count captures scans, inline work, copying or the cost of rendering.

The [shared timer](../snapshot.mjs) prepares inputs and fresh streams before starting each measurement. It alternates order over four warmups and twelve measured pairs. The loop calls `update(fullSource)` and consumes each array length. It includes natural garbage collection. Results include median wall and process CPU milliseconds per document and a pooled nearest-rank p95 per write. Each speedup is the median of paired Iris wall time divided by marked-incremental wall time. Below one favors Iris. The report counts pair wins and documents with median ratios above one separately.
