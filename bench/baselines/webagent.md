# WebAgent token snapshot adapter

[Streaming lexer at ce2d5c8](https://github.com/LelouchHe/webagent/blob/ce2d5c89e165f028d59714156de0ce1c96a6809b/public/js/markdown-stream.ts#L388-L628) · [Math guard](https://github.com/LelouchHe/webagent/blob/ce2d5c89e165f028d59714156de0ce1c96a6809b/public/js/math.ts#L31-L84) · [MIT](https://github.com/LelouchHe/webagent/blob/ce2d5c89e165f028d59714156de0ce1c96a6809b/LICENSE) · [Declared Marked ^18.0.2](https://github.com/LelouchHe/webagent/blob/ce2d5c89e165f028d59714156de0ce1c96a6809b/package.json)

Run from the package root with Node 26.15.1.

```sh
npm ci --ignore-scripts
npm run build:lib
node bench/webagent.mjs --check
node bench/webagent.mjs
```

The [driver](../webagent.mjs) uses the original chunk boundaries for all [15 synthetic documents](../../fixtures/cases.ts). With `--check` it prints parity counts without timing or replacing saved results. To check one document, append its ID after `--check`, for example `mixed-gfm`. A full run writes [raw samples and summaries](../../results/webagent.json) and a [report](../../results/webagent.md).

## What runs

The [adapter](webagent.mjs) pins SHA-256 digests for both original TypeScript files and the MIT notice. Each run verifies the ignored `bench/baselines/.webagent/` cache and fetches any missing or changed file from the pinned commit. The streaming source has Git blob ID `bf6593f80719c0ee8d9bbc9187a825da885a221d`.

The generated TypeScript module includes the license, the Marked import and void tags from lines 16–23 and 346–363 of `markdown-stream.ts`, and the block types, `mergeUnclosedBlocks` and `incrementalLex` from lines 388–628. Lines 31–84 of `math.ts` supply the fence helpers and unclosed display-math guard. Node loads the original function bodies with stock Marked 18.1.2. The benchmark excludes the application's math extension, HTML rendering, sanitization, highlighting, and DOM caches for list items and table rows.

WebAgent's [public renderer](https://github.com/LelouchHe/webagent/blob/ce2d5c89e165f028d59714156de0ce1c96a6809b/public/js/markdown-stream.ts#L1198-L1316) updates a host element. The benchmark adapts its internal lexer to produce a complete token array. Each stream starts with empty raw and type caches and an empty definition memo. The adapter updates those caches on raw misses and trims them to the current block count. It keeps the internal performance clock calls and passes the complete source on every update.

Stable groups carry `tokens: null`. The adapter retains the prior tokens at those indices and takes each freshly returned group as supplied, even when its raw text matches. It flattens the groups in order and attaches the links dictionary shared by the new tail groups. With no tail group it uses an empty null-prototype dictionary. The adapter never re-lexes a group, revisits earlier references, merges dictionaries, or consults the reference result. Timing includes this token snapshot conversion. The comparison cannot establish how quickly WebAgent renders a page.

## Parity and timing

Before timing each document, the driver compares both snapshots at every prefix with `marked.lexer(source)` using deep strict equality including `links`. A mismatch in `stream.update(source)` stops the run. A mismatch in the WebAgent adapter excludes that entire document from timing and leaves only its `parity` record. The JSON includes zero-based mismatch indices, separate counts for array elements and links, and aggregate exact rates. The report numbers writes from one.

The audit also records WebAgent's total skipped prefix groups, UTF-16 units sent to the tail lexer, calls with a nonempty tail starting at offset zero, and math rollbacks. The local library reports its whole-source calls, block lexer units and reference recoveries. These counters exclude other work such as prefix scans and array copies.

The [shared timer](../snapshot.mjs) alternates order for four warmups and twelve measured pairs per eligible document. Fresh streams and full input prefixes are prepared outside timing. The loop calls `update(source)` and consumes each array's length. Natural garbage collection is included. Samples record elapsed wall time, process CPU and per-update latency in milliseconds. Summaries give median stream wall and CPU times and pooled nearest-rank p95 update latency.

Speedup is the median of the twelve paired ratios of adapter wall time divided by marked-incremental wall time. A value below one favors the adapter. Each document records how many rounds favored marked-incremental. The overall win count is the number of eligible documents with a median above one.
