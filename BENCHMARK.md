# Reproducing the lexer comparison

[Measured results and raw data](results/README.md) · [Original inputs](fixtures/cases.ts) · [Additional inputs](fixtures/holdout.ts) · [Drivers](bench/arms.mjs)

## Run from a fresh checkout

Use a full Git checkout so setup can read the previous implementation at `21d6fe1`. Use Node 26.15.1 for the recorded environment. The adapters use Node's built-in TypeScript support. All lexers use the locked Marked 18.1.2 dependency. No registry installation of this prototype is necessary.

```sh
npm ci --ignore-scripts
npm test
npm run test:extended
npm run test:stress
npm run test:specs
npm run bench:all
```

The first three test runs are offline after installation. The stress run uses a second generator with 800,000 streams and 2.6 million prefix checks. It also checks that later writes left older snapshots intact. The spec test downloads two [pinned Marked inputs](https://github.com/markedjs/marked/tree/5beecae42b0beb07eaccc3a732560f56867a8301/test/specs/gfm) and checks their digests. For each example it compares every character prefix, with and without a preceding heading and with a trailing paragraph. It checks Marked token equivalence under GFM. The expected HTML in those fixtures is outside the test.

The benchmark setup downloads fixed upstream snapshots and license files into ignored directories. Source digests are verified before the adapters run. The benchmark scripts do not ship in the library package. Recompute only the report with `npm run bench:report`. To try a shorter smoke run set `ROUNDS=1` before running `npm run bench:all`. Each run replaces the local results.

## Which comparisons are meaningful?

| Arm          | Contract                                                                                                                                                                                                      |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| full         | Stock `marked.lexer` on the complete prefix                                                                                                                                                                   |
| previous     | The immutable [initial implementation](https://github.com/himself65/marked-incremental/blob/21d6fe19f571008f53240d3576bb888483288410/index.js) extracted from Git, digest checked and run in the same process |
| incremental  | This project's `write(chunk)` with the whole TokensList returned                                                                                                                                              |
| vecto        | VectoJS PR 338's full pass followed by lexAppend                                                                                                                                                              |
| vecto-main   | A later pinned VectoJS snapshot that includes additional guards                                                                                                                                               |
| hawk         | Hawk's append API returns plain arrays, with a separate full pass at close                                                                                                                                    |
| qwen-cli     | Original CLI tokenization and cache with its configured grammar                                                                                                                                               |
| qwen-stock   | Local control retaining Qwen's window boundaries with the stock grammar                                                                                                                                       |
| split        | Streamdown's own string block splitter, compared with fresh uncached splits                                                                                                                                   |
| split-marked | A local composition of the splitter and stock Marked. It reuses leading blocks and falls back for definitions                                                                                                 |

See [VectoJS and Hawk sources](bench/baselines/vecto-hawk.md) and [Streamdown and Qwen Code sources](bench/baselines/streamdown-qwen.md) for upstream revisions, licenses, declared dependency ranges and exact adapter adjustments. Hawk and Qwen normally target Marked 17. The common-engine experiment only describes these pinned configurations. The raw splitter does less work than a full inline lexer. The CLI and Hawk expose different metadata. Only the full-token arms that passed every prefix check support direct token-equivalence comparisons on this workload.

## Procedure

1. Generate eight synthetic field-note documents and six independently written rail scenarios. The latter use different seeds and content, including CRLF, multilingual text, nested markup and references. They were used during validation and are not a hidden validation set. All implementations get exactly the same strings in the same order. Uniform and deterministic weighted chunks can cut through lines, cells and escapes. No boundary hints go to the lexer.
2. Run the audit separately. Compare every result with a fresh full lex of that exact prefix, using Node's deep strict equality. Check array elements and the link dictionary independently. Check the final output after the optional close operation. For equal blocks, rows and inline spans in changing paragraphs at the same position in consecutive reference outputs, measure how often each implementation returns the same object. One row may count many times.
3. During the audit only, count calls to the shared `Lexer.prototype.lex` receiving the entire raw or normalized prefix. This includes the first update and a growing single block. Count UTF-16 input units, including repeated headers and the direct inline suffix units reported by this prototype. Literal writes can construct simple tokens without any lexer call. The probe cannot see the separate CLI module or calls to lower-level block tokenization. Work counts do not measure elapsed time.
4. Time the writes on the same Node process. Each case has two warmups for each arm followed by two complete rotations of ten positions, with reversed order in the second cycle. Each arm starts with a fresh stream and a forced GC outside timing. Cache-clearing, asynchronous factory setup and imports are outside timing. A check of the output length consumes each snapshot. No token serialization, deep comparisons, parser, DOM or UI work is included. Strings can remain lazy in V8, which especially benefits the single literal path.
5. Record wall time, process CPU and individual write latency. Process CPU includes concurrent runtime work such as garbage collection. Use the median of paired baseline/candidate wall ratios and report the pooled nearest-rank write p95. Time any close operation separately. Tiny timings are sensitive to overhead and host load. The machine was shared, and load varied substantially.
6. Measure heap separately in one fresh child process per case and arm. Sample V8 heap after each write, then force GC while keeping the final snapshot and stream alive. Report deltas from the empty stream after GC. A single cold sample includes initialization, can miss within-write allocations, and does not estimate total RSS or sustained memory use.

7. In a separate process compare stock `new Marked()`, the previous extension and the current extension. Every prefix must yield the exact stock HTML. Time synchronous `parse(sourceSoFar)` and the UTF-8 byte length of the result, with three warmups and 12 measured rounds, alternating direction every three rounds. Inputs are prepared in advance. Natural GC is included. This measures the full-source hook and HTML creation, independently of any DOM, React or other rendering work.

## Interpretation

- The growing 500-row table reused all 17,723 unchanged row observations. Relative to the pinned VectoJS main snapshot, per-write p95 fell from 2.55 ms to 0.096 ms and sampled peak heap above an empty stream fell from 16.59 to 4.85 MiB. Both retained around 2 MiB after GC. Header replay and copying a growing array of references still have a cost.
- In `rich-long`, the first 88 units went through block lexing. Another 6,641 went directly to inline lexing, down from 184,406 units in the previous implementation. 12,120 out of 12,126 equal inline positions kept their references. The more complex `cue-review` showed no reliable gain. A single closed span is insufficient when earlier text may contain an opener.
- In `late-defs`, the two definition-bearing writes still caused full passes. Most savings came from no longer keeping closed blockquotes live across a blank line before an ordered list. Total lexer input fell from 24,803 to 20,613 units. In `transfer-guide`, stable definitions allow suffix processing on 82 out of 94 writes.
- The literal paragraph path avoids Marked calls on `short-paragraphs`. This is specific to a conservative input subset. Mixed GFM was slower than the previous revision in 13 of 20 token rounds, and the short `last-bus` stream lost to VectoJS main in 17 of 20. Extra eligibility checks and metadata have costs. Small differences are sensitive to load. Avoid inferring a universal speedup.

The original motivating discussion is [Marked #4566](https://github.com/markedjs/marked/discussions/4566). This experiment uses measured writes on synthetic inputs and no precomputed Markdown boundaries. Results describe a lexer API in Node on one machine. The separate HTML measurements do not establish browser rendering, network latency or speedups on other runtimes or arbitrary Markdown.
