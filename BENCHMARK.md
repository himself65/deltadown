# Reproducing the lexer comparison

[Measured results and raw data](results/README.md) · [Inputs](bench/cases.mjs) · [Drivers](bench/arms.mjs)

## Run from a fresh checkout

Use Node 26.15.1 for the recorded environment. The adapters use Node's built-in TypeScript support. All lexers use the locked Marked 18.1.2 dependency. No registry installation of this prototype is necessary.

```sh
npm ci --ignore-scripts
npm test
npm run test:extended
npm run test:specs
npm run bench:all
```

The first two test runs are offline after installation. The spec test downloads two [pinned Marked inputs](https://github.com/markedjs/marked/tree/5beecae42b0beb07eaccc3a732560f56867a8301/test/specs/gfm) and checks their digests. For each example it compares every character prefix, with and without a preceding heading and with a trailing paragraph. It checks Marked token equivalence under GFM. The expected HTML in those fixtures is outside the test.

The benchmark setup downloads fixed upstream snapshots and license files into ignored directories. Source digests are verified before the adapters run. The benchmark scripts do not ship in the library package. Recompute only the report with `npm run bench:report`. To try a shorter smoke run set `ROUNDS=1` before running `npm run bench:all`. Each run replaces the local results.

## Which comparisons are meaningful?

| Arm          | Contract                                                                                                      |
| ------------ | ------------------------------------------------------------------------------------------------------------- |
| full         | Stock `marked.lexer` on the complete prefix                                                                   |
| incremental  | This project's `write(chunk)` with the whole TokensList returned                                              |
| vecto        | VectoJS PR 338's full pass followed by lexAppend                                                              |
| vecto-main   | A later pinned VectoJS snapshot that includes additional guards                                               |
| hawk         | Hawk's append API returns plain arrays, with a separate full pass at close                                    |
| qwen-cli     | Original CLI tokenization and cache with its configured grammar                                               |
| qwen-stock   | Local control retaining Qwen's window boundaries with the stock grammar                                       |
| split        | Streamdown's own string block splitter, compared with fresh uncached splits                                   |
| split-marked | A local composition of the splitter and stock Marked. It reuses leading blocks and falls back for definitions |

See [VectoJS and Hawk sources](bench/baselines/vecto-hawk.md) and [Streamdown and Qwen Code sources](bench/baselines/streamdown-qwen.md) for upstream revisions, licenses, declared dependency ranges and exact adapter adjustments. Hawk and Qwen normally target Marked 17. The common-engine experiment only describes these pinned configurations. The raw splitter does less work than a full inline lexer. The CLI and Hawk expose different metadata. Only the full-token arms that passed every prefix check support direct token-equivalence comparisons on this workload.

## Procedure

1. Generate eight synthetic field-note documents. All implementations get exactly the same strings in the same order. Uniform and deterministic weighted chunks can cut through lines, cells and escapes. No boundary hints go to the lexer.
2. Run the audit separately. Compare every result with a fresh full lex of that exact prefix, using Node's deep strict equality. Check array elements and the link dictionary independently. Check the final output after the optional close operation. For equal blocks and rows at the same position in consecutive reference outputs, measure how often each implementation returns the same object. One row may count many times.
3. During the audit only, count calls to the shared `Lexer.prototype.lex` receiving the entire prefix. This includes the first update and a growing single block. Count UTF-16 input units, including repeated headers. The probe cannot see the separate CLI module or calls to lower-level block tokenization. Work counts do not measure elapsed time.
4. Time the writes on the same Node process. Each case has two warmups for each arm followed by two complete rotations of nine positions, with reversed order in the second cycle. Each arm starts with a fresh stream and a forced GC outside timing. Cache-clearing, asynchronous factory setup and imports are outside timing. A check of the output length consumes each snapshot. No token serialization, deep comparisons, parser, DOM or UI work is included. Strings can remain lazy in V8, which especially benefits the single literal path.
5. Record wall time, process CPU and individual write latency. Process CPU includes concurrent runtime work such as garbage collection. Use the median of paired baseline/candidate wall ratios and report the pooled nearest-rank write p95. Time any close operation separately. Tiny timings are sensitive to overhead and host load. The machine was shared, and load varied substantially.
6. Measure heap separately in one fresh child process per case and arm. Sample V8 heap after each write, then force GC while keeping the final snapshot and stream alive. Report deltas from the empty stream after GC. A single cold sample includes initialization, can miss within-write allocations, and does not estimate total RSS or sustained memory use.

## Interpretation

The most informative cases are the open tables. When the header is fixed, completed cells need no further inline work. An ambiguous end row is still parsed by Marked, including escaped pipes. Header replay and copying a growing array of row references have a cost. Rich inline prose without a safe split point still sends every prefix to Marked. Short paragraphs incur bookkeeping and comparisons. Late definitions invalidate prior inline results, so this implementation falls back for the rest of the stream.

The original motivating discussion is [Marked #4566](https://github.com/markedjs/marked/discussions/4566). This experiment uses measured writes on synthetic inputs and no precomputed Markdown boundaries. Results describe a lexer API in Node on one machine. They do not imply the same speedups for rendering, networking, full-source `parse()`, other runtimes or arbitrary Markdown.
