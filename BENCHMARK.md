# Reproducing the lexer comparison

[Measured results and raw data](results/README.md) · [Original inputs](fixtures/cases.ts) · [Additional inputs](fixtures/holdout.ts) · [Drivers](bench/arms.mjs)

## Run from a fresh checkout

Use a full Git checkout so setup can read the previous implementation at `0ef7d7a`. Use Node 26.15.1 for the recorded environment. The adapters use Node's built-in TypeScript support. All lexers use the locked Marked 18.1.2 dependency. No registry installation of this prototype is necessary.

```sh
npm ci --ignore-scripts
npm test
npm run test:extended
npm run test:stress
npm run test:specs
npm run bench:all
npm run bench:mixed
```

The first three test runs are offline after installation. The extended run also covers table interruptions, escaped pipes and split Unicode across 10,094 targeted streams. Another 10,128 streams check lists against full token snapshots and HTML, including task markers, trailing spaces, changes in indentation and late definitions. The paragraph suite checks 40,566 prefixes of 10,042 streams, including blank-line transitions, earlier snapshot immutability and HTML. The stress run uses a second generator with 800,000 streams and 2.6 million prefix checks. It also checks that later writes left older snapshots intact. The spec test downloads two [pinned Marked inputs](https://github.com/markedjs/marked/tree/5beecae42b0beb07eaccc3a732560f56867a8301/test/specs/gfm) and checks their digests. For each example it compares every character prefix, with and without a preceding heading and with a trailing paragraph. It checks Marked token equivalence under GFM. The expected HTML in those fixtures is outside the test.

The benchmark setup downloads fixed upstream snapshots and license files into ignored directories. Source digests are verified before the adapters run. The benchmark scripts do not ship in the library package. Recompute only the report with `npm run bench:report`. To try a shorter smoke run set `ROUNDS=1` before running `npm run bench:all`. The full benchmark replaces the local results for all cases. The separate `bench:mixed` command always runs at full length and writes only `results/mixed.json`.

## Which comparisons are meaningful?

| Arm          | Contract                                                                                                                                                                                                      |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| full         | Stock `marked.lexer` on the complete prefix                                                                                                                                                                   |
| previous | The [pre-optimization build](https://github.com/himself65/marked-incremental/commit/0ef7d7a8c3500876894a5e9f3bad26164c1a46ea) extracted from Git and rebuilt with the same tsdown version and installed Marked |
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

## Mixed Markdown

This comparison freezes [0ef7d7a](https://github.com/himself65/marked-incremental/tree/0ef7d7a8c3500876894a5e9f3bad26164c1a46ea) as the previous implementation. The [earlier run](https://github.com/himself65/marked-incremental/blob/0ef7d7a8c3500876894a5e9f3bad26164c1a46ea/results/README.md) measured 0.92× vs VectoJS main on the same input. Use within-run ratios to estimate the effect of the new code. The host load changed between runs.

For the original 61 updates, the current implementation took 0.475 ms per stream and the pinned [VectoJS main snapshot](bench/baselines/vecto-hawk.md) took 0.539 ms. The median paired speedup was 1.11× with 15 wins in 20 rounds. Against the previous implementation it was 1.22×. Per-write p95 fell from 19.04 to 16.71 µs, compared with 18.12 µs for VectoJS main. Process CPU was nearly flat vs VectoJS main (1.344 vs 1.328 ms). These are full token snapshots, including links.

### Why the time changed

- Of 61 chunks, 51 contain a newline. When the first one starts an exact blank line and a new unindented block, a guarded single-line paragraph can now keep its committed inline spans. Only the pending inline text and the following blocks need lexing. HTML state, unresolved definitions and ambiguous boundaries still trigger conservative handling.
- Both revisions made 57 block calls. Block input fell from 7,281 to 4,401 UTF-16 units. Direct inline input rose from 352 to 1,360 units across 19 calls instead of four. The two open tables ended at blank lines, saving 185 units of table probes. Total counted input fell from 7,818 to 5,761 units. VectoJS main received 8,120 units. Counts describe work passed to Marked, not a speedup factor.
- Unchanged inline children reused by identity rose from 8 to 98 out of 112. The literal filter avoids allocating split arrays for common markup. The boundary scan skips sources without blank lines and stops before the first impossible cut. Task lists still use stock parsing for ambiguous siblings.
- The [Lean models](proofs/README.md) state the assumptions behind paragraph closure, early rejection and scan termination. Exact token and HTML checks cover all 1,267 prefixes across all 15 cases for the current implementation.

### Sensitivity to warmup and chunk size

[Reproduction driver](bench/mixed.mjs) · [Raw paired samples](results/mixed.json)

The first row repeats the original ten-arm procedure in six fresh Node processes. Each uses the same two warmups, forced GC and per-write clock reads. The following rows use four full-token implementations in a warm process, with natural GC and one timer per batch. Each sequence gets eight warmups and sixteen measured rounds in rotating order. Each round times four fresh streams, or two when the sequence exceeds 100 writes. Stream construction and parity checks stay outside timing. Several conditions change together, so the difference between rows cannot be assigned to GC or JIT alone.

Random chunks are sampled uniformly between half and one-and-a-half times the indicated target, inclusive. The last chunk may be shorter. All sizes use the same synthetic source, six seeded schedules each, with no boundary hints. The driver checks all implementations at every prefix against stock Marked. The table gives median paired elapsed-time ratios. Ranges describe the six separate run medians, with no confidence interval implied.

| Schedule | vs 0ef7d7a | vs VectoJS PR | vs VectoJS main | Range vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original · ten arms | 1.18× | 1.02× | 1.09× | 1.03–1.22× | 81/120 |
| Original · warm | 1.36× | 1.29× | 1.38× | 1.26–1.52× | 86/96 |
| 8 units · warm | 1.26× | 2.01× | 2.12× | 1.96–2.42× | 96/96 |
| 16 units · warm | 1.23× | 1.64× | 1.70× | 1.52–1.87× | 93/96 |
| 32 units · warm | 1.31× | 1.49× | 1.58× | 1.53–1.66× | 88/96 |
| 64 units · warm | 1.34× | 1.27× | 1.34× | 1.27–1.38× | 86/96 |
| 80 units · warm | 1.36× | 1.30× | 1.34× | 1.18–1.46× | 86/96 |
| 128 units · warm | 1.26× | 1.22× | 1.26× | 1.16–1.36× | 88/96 |
| 256 units · warm | 1.17× | 1.11× | 1.18× | 1.04–1.27× | 82/96 |

The repeated ten-arm comparison falls short of a consistent 1.20× speedup. The larger gains on small chunks reflect more chances to reuse the previous inline prefix. The result covers one document and one machine. Reordering these same inputs does not create independent samples of real traffic. The single-case HTML comparison improved by 1.08× vs the previous version, with 7 of 12 paired wins. Some workloads were slower, including 0.96× for HTML on the 200-row random table and short paragraphs. Measure rendering and layout independently in each consumer.

The original discussion is [Marked #4566](https://github.com/markedjs/marked/discussions/4566). The [browser demo](demo/README.md) uses the same 15 inputs with a Web Worker and five rounds. It reads HTML length in UTF-16 units while the Node HTML driver consumes UTF-8 byte length.
