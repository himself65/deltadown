# Reproducing the lexer comparison

[Measured results and raw data](results/README.md) · [Original inputs](fixtures/cases.ts) · [Additional inputs](fixtures/holdout.ts) · [Drivers](bench/arms.mjs)

## Run from a fresh checkout

Use a full Git checkout so setup can read the previous implementation at `bc84fdf`. Use Node 26.15.1 for the recorded environment. The adapters use Node's built-in TypeScript support. All lexers use the locked Marked 18.1.2 dependency. No registry installation of this prototype is necessary.

```sh
npm ci --ignore-scripts
npm test
npm run test:extended
npm run test:stress
npm run test:specs
npm run bench:all
npm run bench:mixed
npm run bench:target
npm run bench:independent
npm run bench:field
```

The first three test runs are offline after installation. The extended run also covers table interruptions, escaped pipes and split Unicode across 10,094 targeted streams. Another 10,128 streams check lists against full token snapshots and HTML, including task markers, trailing spaces, changes in indentation and late definitions. The paragraph suite checks 40,566 prefixes of 10,042 streams, including blank-line transitions, earlier snapshot immutability and HTML. The span suite checks tokens, HTML and old snapshots at 31,543 prefixes of 10,024 streams. The definition suite adds 1,618 checks from 245 streams, including nested quotes, lists, incomplete titles and duplicate definitions. The stress run uses a second generator with 800,000 streams and 2.6 million prefix checks. It also checks that later writes left older snapshots intact. The spec test downloads two [pinned Marked inputs](https://github.com/markedjs/marked/tree/5beecae42b0beb07eaccc3a732560f56867a8301/test/specs/gfm) and checks their digests. For each example it compares every character prefix, with and without a preceding heading and with a trailing paragraph. It checks Marked token equivalence under GFM. The expected HTML in those fixtures is outside the test.

The benchmark setup downloads fixed upstream snapshots and license files into ignored directories. Source digests are verified before the adapters run. The benchmark scripts do not ship in the library package. Recompute only the report with `npm run bench:report`. To try a shorter smoke run set `ROUNDS=1` before running `npm run bench:all`. The full benchmark replaces the local results for all cases. The separate `bench:mixed` command always runs at full length and writes only `results/mixed.json`.

## Which comparisons are meaningful?

| Arm          | Contract                                                                                                                                                                                                      |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| full         | Stock `marked.lexer` on the complete prefix                                                                                                                                                                   |
| previous | The [pre-optimization build](https://github.com/himself65/marked-incremental/commit/bc84fdff0a9c0bed57b880753447e4c622f13448) extracted from Git and rebuilt with the same tsdown version and installed Marked |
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
3. During the audit only, count calls to the shared `Lexer.prototype.lex` receiving the entire raw or normalized prefix. This includes the first update and a growing single block. Count UTF-16 input units, including repeated headers, direct inline calls for suffixes and cells, and probes to the stock GFM table rule. The synthetic five-unit recognition header counts each time. The stock lexer may do internal work beyond its measured input. Both literal and simple formatted writes can construct tokens without calling Marked. Local scans and allocations still take time. The probe cannot see the separate CLI module or calls to lower-level block tokenization. Work counts do not measure elapsed time.
4. Time the writes on the same Node process. Each case has two warmups for each arm followed by two complete rotations of ten positions, with reversed order in the second cycle. Each arm starts with a fresh stream and a forced GC outside timing. Cache-clearing, asynchronous factory setup and imports are outside timing. A check of the output length consumes each snapshot. No token serialization, deep comparisons, parser, DOM or UI work is included. Strings can remain lazy in V8, which especially benefits the single literal path.
5. Record wall time, process CPU and individual write latency. Process CPU includes concurrent runtime work such as garbage collection. Use the median of paired baseline/candidate wall ratios and report the pooled nearest-rank write p95. Time any close operation separately. Tiny timings are sensitive to overhead and host load. The machine was shared, and load varied substantially.
6. Measure heap separately in one fresh child process per case and arm. Sample V8 heap after each write, then force GC while keeping the final snapshot and stream alive. Report deltas from the empty stream after GC. A single cold sample includes initialization, can miss within-write allocations, and does not estimate total RSS or sustained memory use.
7. In a separate process compare stock `new Marked()`, the previous extension and the current extension. Every prefix must yield the exact stock HTML. Time synchronous `parse(sourceSoFar)` and the UTF-8 byte length of the result, with three warmups and 12 measured rounds, alternating direction every three rounds. Inputs are prepared in advance. Natural GC is included. This measures the full-source hook and HTML creation, independently of any DOM, React or other rendering work.

## Mixed Markdown

We pinned [P1 at bc84fdf](https://github.com/himself65/marked-incremental/tree/bc84fdff0a9c0bed57b880753447e4c622f13448) and [VectoJS main at 571430d](bench/baselines/vecto-hawk.md). The [prior run](https://github.com/himself65/marked-incremental/blob/bc84fdff0a9c0bed57b880753447e4c622f13448/BENCHMARK.md#mixed-markdown) measured 1.11× vs VectoJS main. Use the paired results within each run to compare implementations. The host was shared, and load changed during the measurement.

**Target.** On the original 61 updates, the median paired ratio of VectoJS main time to our time must exceed 1.20 in the full suite and separately in each of six fresh processes. Each process keeps the same two warmups, ten implementations, forced GC, per-write timers and 20 measured rounds. Run `npm run bench:target` against the two complete result files. This manual check uses unrounded numbers. A ratio of 1.20 means 16.7% less elapsed time.

| Full tokens | Median ms per stream | CPU ms | Write p95 µs | Speedup | Wins |
| --- | ---: | ---: | ---: | ---: | ---: |
| Current | 0.305 | 1.223 | 16.71 | — | — |
| P1 | 0.540 | 1.458 | 19.29 | 1.74× | 20/20 |
| VectoJS main | 0.582 | 1.476 | 19.92 | 1.84× | 20/20 |
| VectoJS PR 338 | 0.538 | 1.410 | 19.29 | 1.79× | 20/20 |
| Stock Marked | 6.519 | 8.454 | 220.75 | 20.68× | 20/20 |

The separate process medians were 1.937×, 1.449×, 1.884×, 1.929×, 1.782×, 1.847×. Of 120 paired rounds, 119 favored this library and 114 cleared 1.20×. The target describes these medians on one input. Individual writes, other documents and other machines can differ.

### Why the time changed

- A single-line paragraph, simple ATX title or quoted paragraph can now use a small scanner. It accepts self-contained words in emphasis, strong, strikethrough, code and simple root-relative links. It retains an unfinished tail as text only where a subsequent write can revisit it. If the line is known to be a paragraph but its inline syntax is complex, Marked handles the inline text. After an exact, unambiguous gap it can also handle the rest of the blocks independently. HTML state and uncertain boundaries stay with Marked.
- In this fixture the number of block calls went from 57 to 21. Direct inline calls went from 19 to 0. Input to Marked fell from 5,761 to 1,442 UTF-16 units. The previous and current implementations both reused 98 of 112 unchanged inline children. These counters omit work inside the local scanner. A long unfinished phrase or heading can still cause repeated local scans.
- [Lean proofs and executable examples](proofs/README.md) cover successful partitioning, stable concatenation, fallback and LF ownership. The grammar assumptions are explicit. All 1,267 prefixes in the original 15 cases matched stock Marked for complete tokens with links and for HTML.
- In [the HTML run](results/README.md), mixed GFM measured 1.25× vs P1 (11/12 wins). Relative results below 0.96× were absent in this run. This measures HTML serialization only.

### Late references

[First P2 run](https://github.com/himself65/marked-incremental/blob/52d1b3126b83d1409c21be90e8922096852f696d/BENCHMARK.md#mixed-markdown) · [Rebinding implementation](src/references.ts) · [Reference tests](test/definition-edges.ts)

The initial P2 run won the mixed comparison but measured 0.95× vs VectoJS main on late definitions. The follow-up retains stable block structure when a new definition cannot close a label across the checkpoint. It revisits inline inputs containing an opening bracket, preserves unchanged results and keeps nested list and quote children. The first definition still wins. A potentially crossing label, dependent table or task queue can require full recovery. A rejected attempt can pay for both a suffix and a whole-document pass.

| Input | P1 block units | Current block units | Current direct inline units | Rebindings / recoveries | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| late-defs | 20,532 | 9,675 | 4,221 | 2/2 | 1.32× | 1.40× |
| transfer-guide | 27,718 | 6,465 | 10,226 | 10/12 | 1.36× | 5.75× |

### Sensitivity to warmup and chunk size

[Reproduction driver](bench/mixed.mjs) · [Raw paired samples](results/mixed.json)

The first row repeats the original ten-arm procedure in six fresh processes. The remaining rows use four full-token implementations in a single warm process with natural GC. Each sequence has eight warmups and sixteen measured rounds in rotating order. Each batch times four fresh streams, or two above 100 writes. Stream construction and parity checks stay outside timing. Several conditions change together, so the difference cannot be attributed to JIT or GC alone.

Each target size uses six seeded schedules without hints, sampling between half and one-and-a-half times the target UTF-16 units. The last chunk can be shorter. Every implementation is checked against stock Marked at each prefix. Ranges show six run medians.

| Schedule | vs P1 | vs VectoJS PR | vs VectoJS main | Range vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original · ten arms | 1.65× | 1.70× | 1.80× | 1.45–1.94× | 119/120 |
| Original · warm | 2.17× | 2.78× | 2.91× | 2.56–3.14× | 94/96 |
| 8 units · warm | 1.81× | 3.54× | 3.72× | 2.85–3.96× | 96/96 |
| 16 units · warm | 1.86× | 3.11× | 3.40× | 2.86–3.68× | 96/96 |
| 32 units · warm | 1.86× | 2.77× | 2.95× | 2.71–3.23× | 95/96 |
| 64 units · warm | 1.84× | 2.44× | 2.52× | 2.26–2.94× | 93/96 |
| 80 units · warm | 1.99× | 2.51× | 2.64× | 2.42–2.81× | 90/96 |
| 128 units · warm | 1.81× | 2.21× | 2.30× | 2.22–2.38× | 92/96 |
| 256 units · warm | 1.57× | 1.77× | 1.81× | 1.61–2.10× | 92/96 |

### Different documents

[Independent inputs and driver](bench/independent.mjs) · [Raw timings](results/independent.json)

Four synthetic replies were written separately from the original fixtures. Three seeded schedules at each target chunk size yield 1,070 prefixes. Both implementations passed every full-token comparison. One warm process alternates order, consumes the length of each result and includes natural GC. Six warmups precede 16 timed rounds per schedule with four streams per batch. Each cell gives the median speedup vs VectoJS main and wins out of 48 pairs.

| Reply | 16 units | 80 units | 192 units |
| --- | ---: | ---: | ---: |
| troubleshooting | 2.23× (48/48) | 1.67× (47/48) | 1.58× (48/48) |
| workshop | 1.45× (46/48) | 1.08× (41/48) | 1.04× (42/48) |
| menu | 1.86× (47/48) | 1.35× (48/48) | 1.27× (47/48) |
| journal | 2.44× (48/48) | 1.77× (46/48) | 1.77× (48/48) |

### Additional snapshot comparisons

[Adapters, source revisions and contracts](bench/baselines/field.md) · [Raw timings](results/field.json)

Both sides receive complete cumulative strings. HTML includes UTF-8 byte counting. These controls use the same Marked 18.1.2 engine with adaptations documented above. Timing ratios require matching output at every prefix of the document. A dash indicates a different token graph. The OpenTUI Marked snapshot omitted the array's links metadata and missed two payloads in late-defs. The Svelte windowing control matched 1,267 payloads and 704 complete graphs. Both HTML controls matched all 1,267 HTML outputs.

| Document | HTML vs Lovia | HTML vs Svelte windowing + stock renderer | Tokens vs Svelte windowing |
| --- | ---: | ---: | ---: |
| mixed-gfm | 2.31× | 2.69× | — |
| table-500 | 27.23× | 23.14× | 64.29× |
| table-random-200 | 24.62× | 20.11× | — |
| plain-long | 21.49× | 17.57× | 20.77× |
| rich-long | 28.97× | 24.23× | 48.29× |
| fence-long | 5.25× | 4.33× | — |
| late-defs | 1.94× | 1.53× | — |
| short-paragraphs | 2.47× | 2.53× | — |
| cue-review | 14.57× | 14.02× | 11.80× |
| last-bus | 2.86× | 1.54× | — |
| transfer-guide | 4.61× | 1.10× | — |
| departure-board | 13.16× | 17.58× | 37.71× |
| dispatch-log | 3.05× | 2.53× | — |
| display-preview | 3.52× | 6.31× | 8.15× |
| inspections | 18.41× | 13.27× | 15.62× |

The controls cover specific algorithms and output contracts. Raw block splitting, renderer events, native rendering and DOM updates need separate measurements. These results cannot establish a ranking across every Markdown implementation.

[Marked discussion #4566](https://github.com/markedjs/marked/discussions/4566) · [Browser demo](demo/README.md)
