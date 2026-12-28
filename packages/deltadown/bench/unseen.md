# Additional package READMEs

[Results](../results/unseen.md) · [Input manifest and raw samples](../results/unseen.json) · [Driver](unseen.mjs) · [VectoJS source and license](baselines/vecto-hawk.md)

This set tests whether performance on the [earlier README corpus](readmes.md) carries over to other projects and chunk sizes. The 19 documents were selected before running the lexers on this set. They represent developer documentation from one npm dependency graph. They do not estimate the distribution of chat messages. P7 uses this set for regression testing after the first measurements informed implementation choices. The [other documents](other-docs.md) are a separate sample.

## Reproduction

Use Node 26.15.1 and a full checkout containing [P6 at 33aed7c](https://github.com/himself65/deltadown/tree/33aed7c96eb19a724b24493b14f76c40082588ee). From the repository root run

```sh
npm ci
npm run build
node bench/baselines/fetch-vecto-hawk.mjs
node bench/baselines/previous.mjs --p6
node bench/unseen.mjs --check
node bench/unseen.mjs
```

Setup verifies upstream source digests and rebuilds P6 locally. The driver works offline after setup. `--check` runs only the audit and writes no files. Omit the flag to run the audit and measurements and replace both result files. Use `node bench/unseen.mjs --report` to repeat the audit, check the recorded build, controls, driver, inputs and order, recompute summaries and regenerate Markdown without timing.

## Selection

1. Start from non-optional packages directly under `node_modules/` in the [lockfile](https://github.com/himself65/deltadown/blob/d854db2ec79c30f193406b3b11f487429763cd85/package-lock.json), including scoped packages. Exclude the ten earlier packages, Biome and other packages from those same repositories, including the duplicate Playwright README.
2. Keep case-insensitive `README.md` files between 1,500 and 22,000 bytes inclusive. Sort ascending by byte count. Keep the first entry per repository URL from the installed package metadata. This yields 47 projects.
3. Select the midpoint of each of 19 equal rank intervals. For zero-based index `i` from 0 to 18, use rank `floor((i + 0.5) * 47 / 19)`. This samples the size distribution within a 120,000-byte budget. The [driver](unseen.mjs) freezes the resulting names. A failed comparison never changes the sample.
4. Read each complete file as UTF-8 with no edits. The selected files total 117,183 bytes, ranging from 1,591 to 14,273 bytes. The manifest records file names, locked versions, sizes and individual SHA-256 digests. Its ordered digest is `4d41392973e0f1a95be3606691332ff7dafda16a92cc4c77a3202782bf57fa20`.

The [chunk generator](replies.mjs) restarts at the stated seed for every file. Each chunk ranges from half the target to 1.5 times the target in UTF-16 code units, with a possibly shorter last chunk. The 9,397 checks per arm include 9,208 distinct file and offset pairs. The 57 schedules reuse the same 19 documents. Target size, seed and execution order change together, so differences between targets cannot be attributed solely to chunk size. The two shortest 192-unit streams have only 108 measured writes per implementation. Their p95 estimates are especially sensitive to noise.

| Target | Seed | Prefixes |
| ---: | ---: | ---: |
| 16 | 98317 | 7,289 |
| 80 | 98318 | 1,497 |
| 192 | 98319 | 611 |

## Eligibility and timing

The candidate, P6 and VectoJS main at `571430d` use stock Marked 18.1.2. Before timing, compare every returned token list, including its links dictionary, with a fresh `marked.lexer(sourceSoFar)` by deep strict equality. Check each final result and recheck every previously matching snapshot after close. A candidate failure stops timing. A control failure excludes only that control on that document and schedule. Mismatches include the write number, cumulative UTF-16 offset and separate payload and links checks. The audit records final parity, changed snapshots, both builds' lexer counters and VectoJS degradation reasons. Reference recoveries and degraded writes count different events.

Each document and schedule gets six warmup rounds and twelve measured rounds in a single Node process with natural garbage collection. The driver rotates the starting order across streams and balances all six three-engine orders twice during measurement. If only one control qualifies, it alternates the two orders. Each engine starts every round with a fresh stream. The wall and process CPU timers cover writing identical chunks and consuming the length of each returned list. Individual write timers cover the call alone. Timings exclude construction, close, audits, input preparation, serialization and rendering.

Stream wall and CPU times are medians in milliseconds. CPU includes concurrent runtime work. The driver computes each speedup as the median of the twelve within-round control/candidate wall ratios. Win counts use unrounded ratios above one. The update p95 uses the pooled nearest rank for each engine, document and schedule. Raw update durations are stored as rounded nanoseconds for compactness and reported in microseconds. Timer overhead, shared-process optimization and machine load can especially affect short runs. This comparison measures warmed lexer throughput and latency under these schedules.
