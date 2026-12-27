# Reproducing the lexer comparison

[Measured results and raw data](results/README.md) · [Original inputs](fixtures/cases.ts) · [Additional inputs](fixtures/holdout.ts) · [Drivers](bench/arms.mjs)

## Run from a fresh checkout

Use a full Git checkout so setup can read the previous implementation at `73d1f4b`. Use Node 26.15.1 for the recorded environment. The adapters use Node's built-in TypeScript support. All lexers use the locked Marked 18.1.2 dependency. No registry installation of this prototype is necessary.

```sh
npm ci --ignore-scripts
npm test
npm run test:extended
npm run test:stress
npm run test:specs
npm run bench:all
```

The first three test runs are offline after installation. The extended run also covers table interruptions, escaped pipes and split Unicode across 10,094 targeted streams. Another 10,128 streams check lists against full token snapshots and HTML, including task markers, trailing spaces, changes in indentation and late definitions. The stress run uses a second generator with 800,000 streams and 2.6 million prefix checks. It also checks that later writes left older snapshots intact. The spec test downloads two [pinned Marked inputs](https://github.com/markedjs/marked/tree/5beecae42b0beb07eaccc3a732560f56867a8301/test/specs/gfm) and checks their digests. For each example it compares every character prefix, with and without a preceding heading and with a trailing paragraph. It checks Marked token equivalence under GFM. The expected HTML in those fixtures is outside the test.

The benchmark setup downloads fixed upstream snapshots and license files into ignored directories. Source digests are verified before the adapters run. The benchmark scripts do not ship in the library package. Recompute only the report with `npm run bench:report`. To try a shorter smoke run set `ROUNDS=1` before running `npm run bench:all`. Each run replaces the local results.

## Which comparisons are meaningful?

| Arm          | Contract                                                                                                                                                                                                      |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| full         | Stock `marked.lexer` on the complete prefix                                                                                                                                                                   |
| previous | The [initial TypeScript build](https://github.com/himself65/marked-incremental/commit/73d1f4b445b95cd5093ba48d54511357083e37b4) extracted from Git and rebuilt with the same tsdown version and installed Marked |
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

1. Generate eight synthetic field-note documents and seven rail scenarios. The first six rail scenarios use different seeds and content, including CRLF, multilingual text, nested markup and references. All were used during validation. The seventh, `inspections`, was added specifically to measure a long nested list after profiling the short reply. All implementations get exactly the same strings in the same order. Uniform and deterministic weighted chunks can cut through lines, cells and escapes. No boundary hints go to the lexer.
2. Run the audit separately. Compare every result with a fresh full lex of that exact prefix, using Node's deep strict equality. Check array elements and the link dictionary independently. Check the final output after the optional close operation. For equal blocks, rows and inline spans in changing paragraphs at the same position in consecutive reference outputs, measure how often each implementation returns the same object. One row may count many times.
3. During the audit only, count calls to the shared `Lexer.prototype.lex` receiving the entire raw or normalized prefix. This includes the first update and a growing single block. Count UTF-16 input units, including repeated headers, direct inline calls for suffixes and cells, and probes to the stock GFM table rule. The synthetic five-unit recognition header counts each time. The stock lexer may do internal work beyond its measured input. Literal writes can construct simple tokens without any lexer call. The probe cannot see the separate CLI module or calls to lower-level block tokenization. Work counts do not measure elapsed time.
4. Time the writes on the same Node process. Each case has two warmups for each arm followed by two complete rotations of ten positions, with reversed order in the second cycle. Each arm starts with a fresh stream and a forced GC outside timing. Cache-clearing, asynchronous factory setup and imports are outside timing. A check of the output length consumes each snapshot. No token serialization, deep comparisons, parser, DOM or UI work is included. Strings can remain lazy in V8, which especially benefits the single literal path.
5. Record wall time, process CPU and individual write latency. Process CPU includes concurrent runtime work such as garbage collection. Use the median of paired baseline/candidate wall ratios and report the pooled nearest-rank write p95. Time any close operation separately. Tiny timings are sensitive to overhead and host load. The machine was shared, and load varied substantially.
6. Measure heap separately in one fresh child process per case and arm. Sample V8 heap after each write, then force GC while keeping the final snapshot and stream alive. Report deltas from the empty stream after GC. A single cold sample includes initialization, can miss within-write allocations, and does not estimate total RSS or sustained memory use.
7. In a separate process compare stock `new Marked()`, the previous extension and the current extension. Every prefix must yield the exact stock HTML. Time synchronous `parse(sourceSoFar)` and the UTF-8 byte length of the result, with three warmups and 12 measured rounds, alternating direction every three rounds. Inputs are prepared in advance. Natural GC is included. This measures the full-source hook and HTML creation, independently of any DOM, React or other rendering work.

## Interpretation

The [first TypeScript revision](https://github.com/himself65/marked-incremental/tree/73d1f4b445b95cd5093ba48d54511357083e37b4) already reuses blocks, rows and simple spans. The separate [earlier measurements](https://github.com/himself65/marked-incremental/blob/73d1f4b445b95cd5093ba48d54511357083e37b4/results/README.md) use an older baseline. Compare paired times within one run.

- The table rule checks whether the whole suffix remains inside a table. Cell processing handles escaped pipes, reuses the partial row when possible and memoizes up to 128 short formatted cell values per open table. HTML fragments are shared by row identity. The token API still copies the row array and a consumer still receives a full HTML string.
- In `cue-review`, complete escaped punctuation, simple HTML tags, code spans and simple links no longer stop inline reuse. The number of full reads dropped from 75 to 2 out of 79. Unclosed delimiters, inline link state and ambiguous references still limit reuse.
- In `display-preview`, recognizing unclosed raw HTML blocks avoids lexing from their start. In `fence-long` the renderer escapes just the new code suffix. The tokenizer was already incremental for this fence.
- In `last-bus` there are 107 tiny writes. The two earlier [TypeScript versions](https://github.com/himself65/marked-incremental/tree/8a5d3ea17c9b6c94cd19f285145b9b239f2c2b12) both sent 5,155 units to Marked. Extending a plain last item now copies just the path through its enclosing lists. Marked still handles new markup from a confirmed sibling. This reduced block calls from 75 to 47 and total units to 2,869. A loose list forces reconsideration of earlier items.
- On `inspections`, the previous version read all 217 prefixes in full. The new version does so 5 times. Cumulative Marked input fell from 404,545 units to 11,258. Literal extension alone still needed 95 full reads in a development run. As with table rows, slicing arrays and emitting complete output still cost time.
- Across the 15 cases the audit checks 1,267 writes. Both TypeScript versions preserve row identity in all 39,818 equal-row comparisons. The number of full inputs fell from 323 to 38. Both versions use 14 cross-block recovery writes. These counts describe different events and must not be added.
- Mixed GFM took 57 block calls and 4 direct inline calls in both versions. With little new work to skip, guard checks and metadata preservation can outweigh savings. Its token throughput was 0.89× the previous version in this run. The prior [14-case run](https://github.com/himself65/marked-incremental/blob/8a5d3ea17c9b6c94cd19f285145b9b239f2c2b12/results/README.md) remains available for comparison. Treat timings close to parity cautiously. These measurements do not establish a universal speedup.

The original discussion is [Marked #4566](https://github.com/markedjs/marked/discussions/4566). See the [browser demo](demo/README.md) for an interactive version using the same input data. The browser uses its own timer, a Web Worker and five rounds. It measures output string length in UTF-16 while the Node HTML driver consumes UTF-8 byte length.
