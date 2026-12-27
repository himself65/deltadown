# Reproducing the lexer comparison

[Measured results and raw data](results/README.md) · [Original inputs](fixtures/cases.ts) · [Additional inputs](fixtures/holdout.ts) · [Drivers](bench/arms.mjs)

## Run from a fresh checkout

Use a full Git checkout so setup can read P1 at `bc84fdf` and the version before the queue optimization at `6bd196e`. Use Node 26.15.1 for the recorded environment. The adapters use Node's built-in TypeScript support. All lexers use the locked Marked 18.1.2 dependency. No registry installation of this prototype is necessary.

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
npm run bench:isolated
```

The first three test runs are offline after installation. The extended run also covers table interruptions, escaped pipes and split Unicode across 10,094 targeted streams. Another 10,128 streams check lists against full token snapshots and HTML, including task markers, trailing spaces, changes in indentation and late definitions. The paragraph suite checks 40,566 prefixes of 10,042 streams, including blank-line transitions, earlier snapshot immutability and HTML. The span suite checks tokens, HTML and old snapshots at 31,543 prefixes of 10,024 streams. The definition suite adds 1,618 checks from 245 streams, including nested quotes, lists, incomplete titles and duplicate definitions. The stress run uses a second generator with 800,000 streams and 2.6 million prefix checks. It also checks that later writes left older snapshots intact. The spec test downloads two [pinned Marked inputs](https://github.com/markedjs/marked/tree/5beecae42b0beb07eaccc3a732560f56867a8301/test/specs/gfm) and checks their digests. For each example it compares every character prefix, with and without a preceding heading and with a trailing paragraph. It checks Marked token equivalence under GFM. The expected HTML in those fixtures is outside the test.

The benchmark setup downloads fixed upstream snapshots and license files into ignored directories. Source digests are verified before the adapters run. The benchmark scripts do not ship in the library package. Recompute only the report with `npm run bench:report`. To try a shorter smoke run set `ROUNDS=1` before running `npm run bench:all`. The full benchmark replaces the local results for all cases. The separate `bench:mixed` command always runs at full length and writes both `results/mixed.json` and `results/tails.json`.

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
| Current | 0.507 | 1.431 | 25.46 | — | — |
| P1 | 0.766 | 1.725 | 25.67 | 1.40× | 20/20 |
| VectoJS main | 0.883 | 1.982 | 29.00 | 1.66× | 20/20 |
| VectoJS PR 338 | 0.892 | 1.781 | 28.63 | 1.67× | 20/20 |
| Stock Marked | 8.796 | 13.149 | 273.88 | 16.71× | 20/20 |

The separate ten-arm process medians were 1.747×, 1.864×, 1.785×, 1.792×, 1.768×, 1.817×. Of 120 paired rounds, 119 favored this library and 117 cleared 1.20×. The target describes these medians on one input. Individual writes, other documents and other machines can differ.

### Why the time changed

- A single-line paragraph, simple ATX title or quoted paragraph can now use a small scanner. It accepts self-contained words in emphasis, strong, strikethrough, code and simple root-relative links. It retains an unfinished tail as text only where a subsequent write can revisit it. If the line is known to be a paragraph but its inline syntax is complex, Marked handles the inline text. After an exact, unambiguous gap it can also handle the rest of the blocks independently. HTML state and uncertain boundaries stay with Marked.
- In this fixture the number of block calls went from 57 to 21. Direct inline calls went from 19 to 0. Input to Marked fell from 5,761 to 1,442 UTF-16 units. The previous and current implementations both reused 98 of 112 unchanged inline children. These counters omit work inside the local scanner. Unrecognized inline syntax and complex headings can still cause repeated scans.
- [Lean proofs and executable examples](proofs/README.md) cover successful partitioning, stable concatenation, fallback and LF ownership. The grammar assumptions are explicit. All 1,267 prefixes in the original 15 cases matched stock Marked for complete tokens with links and for HTML.
- In [the HTML run](results/README.md), mixed GFM measured 1.15× vs P1 (9/12 wins). The HTML comparison includes tokenization and serialization. It excludes DOM work.

### Late references

[First P2 run](https://github.com/himself65/marked-incremental/blob/52d1b3126b83d1409c21be90e8922096852f696d/BENCHMARK.md#mixed-markdown) · [Rebinding implementation](src/references.ts) · [Reference tests](test/definition-edges.ts)

The initial P2 run won the mixed comparison but measured 0.95× vs VectoJS main on late definitions. The follow-up retains stable block structure when a new definition cannot close a label across the checkpoint. It revisits inline inputs containing an opening bracket, preserves unchanged results and keeps nested list and quote children. The first definition still wins. A potentially crossing label, dependent table or task queue can require full recovery. A rejected attempt can pay for both a suffix and a whole-document pass.

| Input | P1 block units | Current block units | Current direct inline units | Rebindings / recoveries | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| late-defs | 20,532 | 9,675 | 4,221 | 2/2 | 1.14× | 1.13× |
| transfer-guide | 27,718 | 6,465 | 10,226 | 10/12 | 1.21× | 3.98× |

### Sensitivity to warmup and chunk size

[Reproduction driver](bench/mixed.mjs) · [Raw paired samples](results/mixed.json)

The first row repeats the original ten-arm procedure in six fresh processes. The remaining rows use four full-token implementations in a single warm process with natural GC. Each sequence has eight warmups and sixteen measured rounds in rotating order. Each batch times four fresh streams, or two above 100 writes. Stream construction and parity checks stay outside timing. Several conditions change together, so the difference cannot be attributed to JIT or GC alone.

Each target size uses six seeded schedules without hints, sampling between half and one-and-a-half times the target UTF-16 units. The last chunk can be shorter. Every implementation is checked against stock Marked at each prefix. Ranges show six run medians.

| Schedule | vs P1 | vs VectoJS PR | vs VectoJS main | Range vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original · ten arms | 1.54× | 1.75× | 1.78× | 1.75–1.86× | 119/120 |
| Original · warm | 2.24× | 2.85× | 2.98× | 2.81–3.32× | 94/96 |
| 8 units · warm | 1.94× | 4.07× | 4.18× | 3.98–4.46× | 96/96 |
| 16 units · warm | 1.94× | 3.39× | 3.44× | 3.10–3.88× | 96/96 |
| 32 units · warm | 2.01× | 3.12× | 3.26× | 3.03–3.48× | 95/96 |
| 64 units · warm | 2.05× | 2.61× | 2.74× | 2.53–3.19× | 95/96 |
| 80 units · warm | 2.09× | 2.71× | 2.81× | 2.59–2.86× | 95/96 |
| 128 units · warm | 2.00× | 2.40× | 2.49× | 2.30–2.70× | 92/96 |
| 256 units · warm | 1.67× | 1.82× | 1.91× | 1.67–2.34× | 92/96 |

### Long lines

[Raw timings](results/tails.json) · [Run before these two additional paths](https://github.com/himself65/marked-incremental/blob/4e1d99d340c2fe7e4b766ce2105101683b75ede9/BENCHMARK.md#mixed-markdown)

After the mixed benchmark, the same warm driver streams a literal ATX heading and a paragraph with one still-open strong delimiter. Each ends with a closer. The six seeded schedules target 32 UTF-16 units per write. The driver checks complete tokens at each prefix, then measures 16 rounds per schedule.

| Input | UTF-16 units | Prefixes | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: |
| heading | 4,230 | 803 | 67.24× | 67.13× |
| unfinished | 4,232 | 803 | 134.95× | 135.48× |

A heading can defer trailing spaces until the next word arrives. A single unmatched marker in an otherwise literal run can stay text while the append contains no potential closer or other markup. The closing write goes back through tokenization. These are favorable cases for repeated appends to one long line. Consumers that read the entire accumulated string at every write also pay to traverse it.

### Different documents

[Independent inputs](bench/replies.mjs) · [Driver](bench/independent.mjs) · [Raw timings](results/independent.json)

Four synthetic replies were written separately from the original fixtures. They became regression tests when we profiled the workshop input. Three seeded schedules at each target chunk size yield 1,070 prefixes. Both implementations passed every full-token comparison. One warm process alternates order, consumes the length of each result and includes natural GC. Six warmups precede 16 timed rounds per schedule with four streams per batch. Each cell gives the median speedup vs VectoJS main and wins out of 48 pairs.

| Reply | 16 units | 80 units | 192 units |
| --- | ---: | ---: | ---: |
| troubleshooting | 2.32× (48/48) | 1.81× (47/48) | 1.89× (48/48) |
| workshop | 1.67× (46/48) | 1.30× (48/48) | 1.26× (48/48) |
| menu | 1.85× (48/48) | 1.46× (47/48) | 1.47× (48/48) |
| journal | 2.63× (48/48) | 1.93× (46/48) | 1.94× (48/48) |

Against P1, 7 of the 15 document medians for tokens were slower. The smallest ratio was 0.789× for display-preview. Against P1, 3 of the 15 document medians for HTML were slower. The smallest ratio was 0.978× for table-random-200. See [document-level wins, elapsed times, p95 and heap samples](results/README.md#eligible-comparisons-by-document).

### Plain jobs in the inline queue

[Before this optimization](https://github.com/himself65/marked-incremental/blob/6bd196e4c561ceb3a5463cb9dedb5b5b881285f1/BENCHMARK.md#different-documents) · [Source](src/spans.ts) · [Lean assumptions](proofs/README.md) · [Isolated process samples](results/isolated.json)

The workshop reply mixes a table, a multi-paragraph quote, nested lists and formatting in 513 UTF-16 units. Its earlier warm medians against VectoJS main were 1.06× at 80 units and 1.04× at 192. Even a short block pass can queue many small cells and list items. The lexer now fills empty destination arrays directly when a single literal token suffices. Marked still controls the queue, including checkbox tokens, recursive calls and HTML state. The mixed document skipped 49 general inline jobs. Across the three workshop schedules the 80-unit target skipped 83 and the 192-unit target skipped 71.

The [isolation check](bench/isolated.mjs) runs after `bench:setup` has prepared VectoJS. The npm command rebuilds the current version and both historical versions and checks 1,131 prefixes including links in the parent process. Six groups cover all six engine orders. Each child times just one engine over all 13 inputs, reversing input order on alternate groups. A round consumes token counts from one original mixed stream or three seeded streams per independent input. Creation and closing stay outside timing. Natural GC is included. Each child uses 16 warmups and 24 measured rounds per input. For each group we divide the control's median time by the current build's median time. The table reports the median of the six ratios. It estimates sensitivity to sharing JIT feedback across engines. Separate processes also experience different host load.

| Input | vs previous queue behavior | vs VectoJS main | Range vs VectoJS | Wins vs VectoJS |
| --- | ---: | ---: | ---: | ---: |
| mixed-gfm | 1.13× | 2.73× | 1.93–4.80× | 6/6 |
| troubleshooting-16 | 1.10× | 2.15× | 1.95–2.67× | 6/6 |
| troubleshooting-80 | 1.09× | 1.85× | 1.61–2.76× | 6/6 |
| troubleshooting-192 | 1.23× | 1.66× | 1.46–2.64× | 6/6 |
| workshop-16 | 1.14× | 1.71× | 1.06–2.59× | 6/6 |
| workshop-80 | 1.16× | 1.21× | 1.16–1.84× | 6/6 |
| workshop-192 | 1.21× | 1.33× | 1.19–1.64× | 6/6 |
| menu-16 | 1.01× | 1.72× | 1.59–2.48× | 6/6 |
| menu-80 | 1.16× | 1.50× | 1.32–1.68× | 6/6 |
| menu-192 | 1.31× | 1.47× | 1.24–1.68× | 6/6 |
| journal-16 | 1.25× | 2.61× | 1.74–3.47× | 6/6 |
| journal-80 | 1.12× | 1.88× | 1.83–2.52× | 6/6 |
| journal-192 | 1.19× | 2.02× | 1.65–2.24× | 6/6 |

### Rechecking regressions against P1

A [second isolation run](results/isolated-local.json) uses the same procedure on the original 15 documents with P1 in place of VectoJS. Each round measures one full stream. All three engines passed 1,267 prefix checks. The table includes every input. Ratios below one indicate a slower current build.

| Input | vs previous queue behavior | vs P1 | Range vs P1 | Wins vs P1 |
| --- | ---: | ---: | ---: | ---: |
| mixed-gfm | 1.073× | 2.249× | 1.79–2.66× | 6/6 |
| table-500 | 1.023× | 1.131× | 0.94–1.53× | 4/6 |
| table-random-200 | 1.016× | 1.132× | 0.68–1.36× | 4/6 |
| plain-long | 0.930× | 1.095× | 1.05–1.29× | 6/6 |
| rich-long | 1.147× | 4.805× | 2.89–8.08× | 6/6 |
| fence-long | 0.922× | 0.905× | 0.74–1.13× | 3/6 |
| late-defs | 1.248× | 1.657× | 1.04–2.13× | 6/6 |
| short-paragraphs | 1.094× | 1.086× | 0.87–1.29× | 4/6 |
| cue-review | 1.093× | 1.149× | 0.93–1.39× | 4/6 |
| last-bus | 1.180× | 1.457× | 1.12–1.81× | 6/6 |
| transfer-guide | 1.165× | 1.697× | 1.33–1.98× | 6/6 |
| departure-board | 1.268× | 0.965× | 0.72–1.52× | 3/6 |
| dispatch-log | 1.160× | 1.253× | 1.00–1.97× | 5/6 |
| display-preview | 1.043× | 1.163× | 0.99–1.97× | 5/6 |
| inspections | 1.231× | 0.976× | 0.63–1.27× | 3/6 |

The isolated median remained below P1 on fence-long, departure-board and inspections. All three ranged across parity. For fence-long the three forward groups favored this build and the three reverse groups favored P1. For display-preview the direction changed between the main suite and this run. Load, scheduling, repeated input order and warmup all vary, so this experiment cannot attribute the gaps to a single cause.

### Additional snapshot comparisons

[Adapters, source revisions and contracts](bench/baselines/field.md) · [Raw timings](results/field.json)

Both sides receive complete cumulative strings. HTML includes UTF-8 byte counting. These controls use the same Marked 18.1.2 engine with adaptations documented above. Timing ratios require matching output at every prefix of the document. A dash indicates a different token graph. The OpenTUI Marked snapshot omitted the array's links metadata and missed two payloads in late-defs. The Svelte windowing control matched 1,267 payloads and 704 complete graphs. Both HTML controls matched all 1,267 HTML outputs.

| Document | HTML vs Lovia | HTML vs Svelte windowing + stock renderer | Tokens vs Svelte windowing |
| --- | ---: | ---: | ---: |
| mixed-gfm | 2.25× | 2.74× | — |
| table-500 | 26.64× | 21.79× | 64.79× |
| table-random-200 | 24.89× | 20.20× | — |
| plain-long | 21.18× | 18.45× | 24.69× |
| rich-long | 26.02× | 24.51× | 48.72× |
| fence-long | 5.13× | 4.42× | — |
| late-defs | 2.07× | 1.63× | — |
| short-paragraphs | 2.48× | 2.66× | — |
| cue-review | 15.45× | 14.33× | 19.60× |
| last-bus | 3.02× | 1.75× | — |
| transfer-guide | 5.28× | 1.13× | — |
| departure-board | 12.69× | 16.42× | 16.33× |
| dispatch-log | 2.90× | 2.77× | — |
| display-preview | 3.61× | 7.01× | 8.25× |
| inspections | 19.74× | 13.64× | 17.63× |

The controls cover specific algorithms and output contracts. Raw block splitting, renderer events, native rendering and DOM updates need separate measurements. These results cannot establish a ranking across every Markdown implementation.

[Marked discussion #4566](https://github.com/markedjs/marked/discussions/4566) · [Browser demo](demo/README.md)
