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
| Current | 0.307 | 1.102 | 19.08 | — | — |
| P1 | 0.525 | 1.494 | 22.25 | 1.73× | 18/20 |
| VectoJS main | 0.561 | 1.664 | 21.46 | 1.83× | 20/20 |
| VectoJS PR 338 | 0.553 | 1.385 | 20.62 | 1.76× | 18/20 |
| Stock Marked | 6.745 | 7.841 | 238.63 | 21.07× | 20/20 |

The separate process medians were 1.932×, 1.950×, 1.922×, 1.858×, 1.964×, 1.937×. Of 120 paired rounds, 120 favored this library and 119 cleared 1.20×. The target describes these medians on one input. Individual writes, other documents and other machines can differ.

### Why the time changed

- A single-line paragraph, simple ATX title or quoted paragraph can now use a small scanner. It accepts self-contained words in emphasis, strong, strikethrough, code and simple root-relative links. It retains an unfinished tail as text only where a subsequent write can revisit it. If the line is known to be a paragraph but its inline syntax is complex, Marked handles the inline text. After an exact, unambiguous gap it can also handle the rest of the blocks independently. HTML state and uncertain boundaries stay with Marked.
- In this fixture the number of block calls went from 57 to 21. Direct inline calls went from 19 to 0. Input to Marked fell from 5,761 to 1,442 UTF-16 units. The previous and current implementations both reused 98 of 112 unchanged inline children. These counters omit work inside the local scanner. Unrecognized inline syntax and complex headings can still cause repeated scans.
- [Lean proofs and executable examples](proofs/README.md) cover successful partitioning, stable concatenation, fallback and LF ownership. The grammar assumptions are explicit. All 1,267 prefixes in the original 15 cases matched stock Marked for complete tokens with links and for HTML.
- In [the HTML run](results/README.md), mixed GFM measured 1.34× vs P1 (11/12 wins). The HTML comparison includes tokenization and serialization. It excludes DOM work.

### Late references

[First P2 run](https://github.com/himself65/marked-incremental/blob/52d1b3126b83d1409c21be90e8922096852f696d/BENCHMARK.md#mixed-markdown) · [Rebinding implementation](src/references.ts) · [Reference tests](test/definition-edges.ts)

The initial P2 run won the mixed comparison but measured 0.95× vs VectoJS main on late definitions. The follow-up retains stable block structure when a new definition cannot close a label across the checkpoint. It revisits inline inputs containing an opening bracket, preserves unchanged results and keeps nested list and quote children. The first definition still wins. A potentially crossing label, dependent table or task queue can require full recovery. A rejected attempt can pay for both a suffix and a whole-document pass.

| Input | P1 block units | Current block units | Current direct inline units | Rebindings / recoveries | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| late-defs | 20,532 | 9,675 | 4,221 | 2/2 | 1.35× | 1.50× |
| transfer-guide | 27,718 | 6,465 | 10,226 | 10/12 | 1.43× | 5.88× |

### Sensitivity to warmup and chunk size

[Reproduction driver](bench/mixed.mjs) · [Raw paired samples](results/mixed.json)

The first row repeats the original ten-arm procedure in six fresh processes. The remaining rows use four full-token implementations in a single warm process with natural GC. Each sequence has eight warmups and sixteen measured rounds in rotating order. Each batch times four fresh streams, or two above 100 writes. Stream construction and parity checks stay outside timing. Several conditions change together, so the difference cannot be attributed to JIT or GC alone.

Each target size uses six seeded schedules without hints, sampling between half and one-and-a-half times the target UTF-16 units. The last chunk can be shorter. Every implementation is checked against stock Marked at each prefix. Ranges show six run medians.

| Schedule | vs P1 | vs VectoJS PR | vs VectoJS main | Range vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original · ten arms | 1.64× | 1.77× | 1.93× | 1.86–1.96× | 120/120 |
| Original · warm | 2.12× | 2.72× | 2.85× | 2.58–2.95× | 90/96 |
| 8 units · warm | 1.78× | 3.64× | 3.73× | 3.53–4.27× | 96/96 |
| 16 units · warm | 1.86× | 3.14× | 3.35× | 3.18–3.52× | 96/96 |
| 32 units · warm | 1.90× | 2.94× | 3.06× | 2.99–3.11× | 95/96 |
| 64 units · warm | 1.94× | 2.49× | 2.57× | 2.45–2.78× | 95/96 |
| 80 units · warm | 1.96× | 2.53× | 2.61× | 2.43–2.70× | 91/96 |
| 128 units · warm | 1.83× | 2.27× | 2.35× | 2.08–2.40× | 89/96 |
| 256 units · warm | 1.52× | 1.71× | 1.75× | 1.61–2.25× | 92/96 |

### Long lines

[Raw timings](results/tails.json) · [Run before these two additional paths](https://github.com/himself65/marked-incremental/blob/4e1d99d340c2fe7e4b766ce2105101683b75ede9/BENCHMARK.md#mixed-markdown)

After the mixed benchmark, the same warm driver streams a literal ATX heading and a paragraph with one still-open strong delimiter. Each ends with a closer. The six seeded schedules target 32 UTF-16 units per write. The driver checks complete tokens at each prefix, then measures 16 rounds per schedule.

| Input | UTF-16 units | Prefixes | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: |
| heading | 4,230 | 803 | 35.02× | 36.45× |
| unfinished | 4,232 | 803 | 134.36× | 133.59× |

A heading can defer trailing spaces until the next word arrives. A single unmatched marker in an otherwise literal run can stay text while the append contains no potential closer or other markup. The closing write goes back through tokenization. These are favorable cases for repeated appends to one long line. Consumers that read the entire accumulated string at every write also pay to traverse it.

### Different documents

[Independent inputs and driver](bench/independent.mjs) · [Raw timings](results/independent.json)

Four synthetic replies were written separately from the original fixtures. Three seeded schedules at each target chunk size yield 1,070 prefixes. Both implementations passed every full-token comparison. One warm process alternates order, consumes the length of each result and includes natural GC. Six warmups precede 16 timed rounds per schedule with four streams per batch. Each cell gives the median speedup vs VectoJS main and wins out of 48 pairs.

| Reply | 16 units | 80 units | 192 units |
| --- | ---: | ---: | ---: |
| troubleshooting | 2.19× (48/48) | 1.66× (46/48) | 1.71× (48/48) |
| workshop | 1.49× (47/48) | 1.06× (45/48) | 1.04× (44/48) |
| menu | 1.81× (47/48) | 1.34× (46/48) | 1.24× (45/48) |
| journal | 2.42× (48/48) | 1.72× (47/48) | 1.71× (48/48) |

The closest independent comparison was the 192-unit workshop stream. The larger chunks contain several distinct Markdown structures in a single write, leaving less prior work to reuse. The complete 15-document suite favored this build over both VectoJS revisions on every document by median wall time. Against P1, 7 token medians and 2 HTML medians were slower. The largest token regression was display-preview at 0.91×. See [all timings, p95 and heap samples](results/README.md).

### Additional snapshot comparisons

[Adapters, source revisions and contracts](bench/baselines/field.md) · [Raw timings](results/field.json)

Both sides receive complete cumulative strings. HTML includes UTF-8 byte counting. These controls use the same Marked 18.1.2 engine with adaptations documented above. Timing ratios require matching output at every prefix of the document. A dash indicates a different token graph. The OpenTUI Marked snapshot omitted the array's links metadata and missed two payloads in late-defs. The Svelte windowing control matched 1,267 payloads and 704 complete graphs. Both HTML controls matched all 1,267 HTML outputs.

| Document | HTML vs Lovia | HTML vs Svelte windowing + stock renderer | Tokens vs Svelte windowing |
| --- | ---: | ---: | ---: |
| mixed-gfm | 2.07× | 2.69× | — |
| table-500 | 25.50× | 22.76× | 64.27× |
| table-random-200 | 24.17× | 19.96× | — |
| plain-long | 20.37× | 18.09× | 24.26× |
| rich-long | 27.98× | 26.24× | 46.79× |
| fence-long | 5.40× | 4.49× | — |
| late-defs | 2.01× | 1.59× | — |
| short-paragraphs | 2.60× | 2.62× | — |
| cue-review | 15.44× | 14.42× | 10.92× |
| last-bus | 2.88× | 1.69× | — |
| transfer-guide | 5.38× | 1.28× | — |
| departure-board | 12.83× | 11.25× | 15.62× |
| dispatch-log | 1.63× | 1.53× | — |
| display-preview | 3.69× | 6.92× | 3.39× |
| inspections | 18.60× | 12.53× | 15.37× |

The controls cover specific algorithms and output contracts. Raw block splitting, renderer events, native rendering and DOM updates need separate measurements. These results cannot establish a ranking across every Markdown implementation.

[Marked discussion #4566](https://github.com/markedjs/marked/discussions/4566) · [Browser demo](demo/README.md)
