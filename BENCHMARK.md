# Reproducing the lexer comparison

[Measured results and raw data](results/README.md) · [Original inputs](fixtures/cases.ts) · [Additional inputs](fixtures/holdout.ts) · [Drivers](bench/arms.mjs)

## Run from a fresh checkout

Use a full Git checkout so setup can read P1 at `bc84fdf`, P2 at `7b89759`, P5 at `58f0f29` and the pre-fix P6 build at `d8692f4`. Use Node 26.15.1 for the recorded environment. The adapters use Node's built-in TypeScript support. The reference and common-engine controls use the locked Marked 18.1.2 dependency. The separate Flowdown native HTML comparison runs its own engine. No registry installation of this prototype is necessary.

```sh
npm ci --ignore-scripts
npm test
npm run test:extended
npm run test:stress
npm run test:specs
npm run test:guards
npm run bench:all
npm run bench:mixed
npm run bench:target
npm run bench:independent
npm run bench:isolated
npm run bench:snapshots
npm run bench:readmes
npm run bench:unseen
npm run bench:webagent
npm run bench:iris
npm run bench:mango
npm run bench:retained
npm run bench:neutralino
node bench/latency.mjs
```

The first three test runs are offline after installation. The extended run also covers table interruptions, escaped pipes and split Unicode across 10,094 targeted streams. Another 10,128 streams check lists against full token snapshots and HTML, including task markers, trailing spaces, changes in indentation and late definitions. The paragraph suite checks 40,566 prefixes of 10,042 streams, including blank-line transitions, earlier snapshot immutability and HTML. The span suite checks tokens, HTML and old snapshots at 31,543 prefixes of 10,024 streams. The definition suite adds 1,618 checks from 245 streams, including nested quotes, lists, incomplete titles and duplicate definitions. The task edge suite adds 8,318 prefixes across 545 streams. The stress run uses a second generator with 800,000 streams and 2.6 million prefix checks. It also checks that later writes left older snapshots intact. The spec test downloads two [pinned Marked inputs](https://github.com/markedjs/marked/tree/5beecae42b0beb07eaccc3a732560f56867a8301/test/specs/gfm) and checks their digests. For each example it compares every character prefix, with and without a preceding heading and with a trailing paragraph. It checks Marked token equivalence under GFM. The expected HTML in those fixtures is outside the test.

The optional [guard sensitivity check](bench/check-guards.mjs) builds the library in temporary directories. The unmodified build passed all 14 assertions from the fourth group of [review regressions](test/review-regressions.test.ts). Each of 14 isolated changes that removed or weakened a guard failed its corresponding assertion. A build or harness error is reported separately. Edits that change the source spelling may require updating the mutations.

The benchmark setup downloads fixed upstream snapshots and license files into ignored directories. Source digests are verified before the adapters run. The benchmark scripts do not ship in the library package. Recompute only the report with `npm run bench:report`. To try a shorter smoke run set `ROUNDS=1` before running `npm run bench:all`. The full benchmark replaces the local results for all cases. The memory, token, phase and HTML reporting scripts verify the library and fixture fingerprints. Rebuild the library after source edits. The separate `bench:mixed` command always runs at full length and writes both `results/mixed.json` and `results/tails.json`.

## Verifying the saved token runs

To check the committed token recording without retiming, install from the lockfile in a full checkout, then run the following on the recorded Node version.

```sh
npm run bench:setup
node bench/baselines/previous.mjs --p2
node bench/baselines/previous.mjs --p5
npm run bench:verify
```

The [recording manifest](results/recording.json) identifies the bundled library, fixture schedule, Marked, older builds, ten-arm drivers and controls, isolated tracks, both README drivers and raw token files. A modified adapter or a stale control build fails verification. The verifier also rechecks the 1.20× threshold, phase counters and README snapshots. A fresh measurement will change the raw files. Create a new manifest with `node bench/recording.mjs --record` only after a complete rerun in a clean checkout. The manifest checks file consistency. It cannot attest how a timing was collected. HTML, heap samples and separate full-source comparisons have their own checks and are outside this token manifest.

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

### Full-source controls

[WebAgent token reconstruction and coverage](results/webagent.md) · [Adapter](bench/baselines/webagent.md)

[Eligibility and results](results/cross-project.md) · [HaarNess and related work](bench/baselines/projection.md) · [Duya and Keryx](bench/baselines/extra.md) · [Flowdown](bench/baselines/flowdown.md) · [Lovia, OpenTUI and Svelte](bench/baselines/field.md)

`bench:snapshots` builds the library and runs the field, extra, Flowdown and HaarNess drivers in four separate processes. The [same timer](bench/snapshot.mjs) alternates pairs for 12 measured rounds after four warmups. Both implementations get the full source prefix, including for token updates. A document qualifies only if every result matches stock Marked. Duya retains its terminal sanitizer but omits its CJK plugin. Keryx receives the stock renderer. Flowdown's native parser and its block splitter with Marked are separate controls. HaarNess runs with a shared block cache and with a fresh cache per stream. See the linked method notes before comparing them.

The separate `bench:webagent` driver adapts [WebAgent’s internal lexer](https://github.com/LelouchHe/webagent/blob/ce2d5c89e165f028d59714156de0ce1c96a6809b/public/js/markdown-stream.ts#L536-L628) to full token snapshots. It retains earlier groups when the lexer supplies only a raw string. Timing includes this adaptation. WebAgent matched 1,201 of 1,267 prefixes. The first differences were write 72 for `late-defs` and write 31 for `transfer-guide`. It was slower on the 13 eligible cases. No browser rendering code runs here.

Additional full-source comparisons use the [Iris token adapter](bench/baselines/iris.md) and [MangoStudio](bench/baselines/mango.md). [Neutralino Python](bench/baselines/neutralino.md) takes deltas, including source assembly in the timer for our HTML extension. All three run with Marked 18.1.2. Their applications declare different Marked versions. The measurements describe the ported configurations.

## Procedure

1. Generate eight synthetic field-note documents and seven rail scenarios. The first six rail scenarios use different seeds and content, including CRLF, multilingual text, nested markup and references. All were used during validation. The seventh, `inspections`, was added specifically to measure a long nested list after profiling the short reply. All implementations get exactly the same strings in the same order. Uniform and deterministic weighted chunks can cut through lines, cells and escapes. No boundary hints go to the lexer.
2. Run the audit separately. Compare every result with a fresh full lex of that exact prefix, using Node's deep strict equality. Check array elements and the link dictionary independently. Check the final output after the optional close operation. For equal blocks, rows and inline spans in changing paragraphs at the same position in consecutive reference outputs, measure how often each implementation returns the same object. One row may count many times.
3. During the audit only, count calls to the shared `Lexer.prototype.lex` receiving the entire raw or normalized prefix. This includes the first update and a growing single block. Count UTF-16 input units, including repeated headers, direct inline calls for suffixes and cells, and probes to the stock GFM table rule. The synthetic five-unit recognition header counts each time. The stock lexer may do internal work beyond its measured input. Both literal and simple formatted writes can construct tokens without calling Marked. Local scans and allocations still take time. The probe cannot see the separate CLI module or calls to lower-level block tokenization. Work counts do not measure elapsed time.
4. Time the writes on the same Node process. Each case has two warmups for each arm followed by two complete rotations of ten positions, with reversed order in the second cycle. Each arm starts with a fresh stream and a forced GC outside timing. Cache-clearing, asynchronous factory setup and imports are outside timing. A check of the output length consumes each snapshot. No token serialization, deep comparisons, parser, DOM or UI work is included. Strings can remain lazy in V8, which especially benefits the single literal path.
5. Record wall time, process CPU and individual write latency. Process CPU includes concurrent runtime work such as garbage collection. Use the median of paired baseline/candidate wall ratios and report the pooled nearest-rank write p95. Time any close operation separately. Tiny timings are sensitive to overhead and host load. The machine was shared, and load varied substantially.
6. Measure heap separately in one fresh child process per case and arm. Sample V8 heap after each write, then force GC while keeping the final snapshot and stream alive. Report deltas from the empty stream after GC. A single cold sample includes initialization, can miss within-write allocations, and does not estimate total RSS or sustained memory use.
7. In a separate process compare stock `new Marked()`, the previous extension and the current extension. Every prefix must yield the exact stock HTML. Time synchronous `parse(sourceSoFar)` and the UTF-8 byte length of the result, with three warmups and 12 measured rounds, alternating direction every three rounds. Inputs are prepared in advance. Natural GC is included. This measures the full-source hook and HTML creation, independently of any DOM, React or other rendering work.

## Mixed Markdown

[19 additional package READMEs](results/unseen.md) · [P6 vs P5](results/phase.md) · [Unmodified package READMEs](results/readmes.md) · [Earlier P2 report](https://github.com/himself65/marked-incremental/blob/7b89759a93111d5c22c916bbcf26a1d8435ccc26/BENCHMARK.md#mixed-markdown) · [All 15 documents](results/README.md) · [Full-source comparisons](results/cross-project.md)

We pinned [P1 at bc84fdf](https://github.com/himself65/marked-incremental/tree/bc84fdff0a9c0bed57b880753447e4c622f13448), P2 at 7b89759, P5 at 58f0f29 and [VectoJS main at 571430d](bench/baselines/vecto-hawk.md). P1 is the previous version in the ten-arm benchmark. The isolated process tests compare P2 and P5 directly with this build. This is a shared machine. Timings from separate runs have different load and warmup histories.

**Target.** The median paired ratio of VectoJS main time to our time must exceed 1.20 on the original 61 updates in the full suite and separately in each of six fresh processes. Each process keeps the same two warmups, ten implementations, forced GC, per-write timers and 20 measured rounds. Run `npm run bench:target` on the recorded results after building. The check compares unrounded medians and verifies that the bundle and input fingerprints agree. A ratio of 1.20 means 16.7% less elapsed time.

| Full tokens | Median ms per stream | CPU ms | Write p95 µs | Speedup | Wins |
| --- | ---: | ---: | ---: | ---: | ---: |
| Current | 0.282 | 1.060 | 18.12 | — | — |
| P1 | 0.578 | 1.437 | 17.71 | 1.85× | 20/20 |
| VectoJS main | 0.670 | 1.794 | 20.92 | 2.11× | 20/20 |
| VectoJS PR 338 | 0.632 | 1.425 | 20.42 | 2.05× | 20/20 |
| Stock Marked | 6.842 | 9.697 | 208.00 | 23.09× | 20/20 |

The six process medians were 2.026×, 2.111×, 1.961×, 2.268×, 2.252×, 2.199×. Of 120 paired rounds, 120 favored this library and 120 cleared 1.20×. The target covers the medians on one input. It cannot guarantee individual writes or other machines.

[Write latency by input position](results/latency.md) traces the slowest updates back to their offsets. On this run, 56 of the 62 samples reaching the candidate p95 came from writes 10, 11 and 26. These writes introduce a partial table header, finish the first table, and move from a later table into prose. The measurements include the engine and runtime together. They cannot attribute those delays to one function.

### Work per stream

The mixed fixture sent 552 UTF-16 units to Marked in 8 block calls, with no direct inline calls. P1 sent 4,401 units in 57 block calls and 1,360 more in 19 direct inline calls. Within the current block passes, 32 literal and 0 formatted inline jobs completed locally. The current build retained 98 of 112 unchanged inline children. These counters omit local scans and allocations. Timing includes them.

The small scanner accepts simple paragraphs, ATX headings, quotes, simple task lists, link and image runs, code fences and self-contained inline formatting. It keeps incomplete spans tentative. New definitions can require revisiting earlier inline inputs or the whole source. [Lean models](proofs/README.md) cover partitioning, reuse and conditional equivalence. The TypeScript implementation is checked separately against Marked including all 1,267 prefixes for tokens, links and HTML.

| Input | P1 block units | Current block units | Direct inline units | Rebindings / recoveries | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| late-defs | 20,532 | 9,675 | 4,221 | 2/2 | 1.16× | 1.20× |
| transfer-guide | 27,718 | 6,465 | 10,226 | 10/12 | 1.11× | 4.00× |

### Sensitivity to warmup and chunk size

[Reproduction driver](bench/mixed.mjs) · [Raw paired samples](results/mixed.json)

The first row repeats the original ten-arm procedure in six fresh processes. The remaining rows use four full-token implementations in a single warm process with natural GC. Each sequence has eight warmups and sixteen measured rounds in rotating order. Each batch times four fresh streams, or two above 100 writes. Stream construction and parity checks stay outside timing. Several conditions change together, so the difference cannot be attributed to JIT or GC alone.

Each target size uses six seeded schedules without hints, sampling between half and one-and-a-half times the target UTF-16 units. The last chunk can be shorter. Every implementation is checked against stock Marked at each prefix. Ranges show six run medians.

| Schedule | vs P1 | vs VectoJS PR | vs VectoJS main | Range vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original · ten arms | 1.87× | 2.10× | 2.13× | 1.96–2.27× | 120/120 |
| Original · warm | 3.30× | 4.33× | 4.49× | 3.90–4.72× | 96/96 |
| 8 units · warm | 2.27× | 4.69× | 4.84× | 4.61–5.06× | 96/96 |
| 16 units · warm | 2.47× | 4.36× | 4.46× | 3.99–4.99× | 96/96 |
| 32 units · warm | 2.58× | 3.98× | 4.14× | 3.49–4.47× | 96/96 |
| 64 units · warm | 2.88× | 3.67× | 3.73× | 3.34–4.24× | 96/96 |
| 80 units · warm | 2.58× | 3.26× | 3.37× | 2.96–4.17× | 95/96 |
| 128 units · warm | 2.86× | 3.53× | 3.66× | 3.11–4.09× | 94/96 |
| 256 units · warm | 2.63× | 2.92× | 3.02× | 2.66–3.44× | 95/96 |

### Long lines

[Raw timings](results/tails.json) · [Run before these two additional paths](https://github.com/himself65/marked-incremental/blob/4e1d99d340c2fe7e4b766ce2105101683b75ede9/BENCHMARK.md#mixed-markdown)

After the mixed benchmark, the same warm driver streams a literal ATX heading and a paragraph with one still-open strong delimiter. Each ends with a closer. The six seeded schedules target 32 UTF-16 units per write. The driver checks complete tokens at each prefix, then measures 16 rounds per schedule.

| Input | UTF-16 units | Prefixes | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: |
| heading | 4,230 | 803 | 81.81× | 86.74× |
| unfinished | 4,232 | 803 | 151.75× | 151.21× |

A heading can defer trailing spaces until the next word arrives. A single unmatched marker in an otherwise literal run can stay text while the append contains no potential closer or other markup. The closing write goes back through tokenization. These are favorable cases for repeated appends to one long line. Consumers that read the entire accumulated string at every write also pay to traverse it.

### Different documents

[Independent inputs](bench/replies.mjs) · [Driver](bench/independent.mjs) · [Raw timings](results/independent.json)

Four synthetic replies were written separately from the original fixtures. They became regression tests when we profiled the workshop input. Three seeded schedules at each target chunk size yield 1,070 prefixes. Both implementations passed every full-token comparison. One warm process alternates order, consumes the length of each result and includes natural GC. Six warmups precede 16 timed rounds per schedule with four streams per batch. Each cell gives the median speedup vs VectoJS main and wins out of 48 pairs.

| Reply | 16 units | 80 units | 192 units |
| --- | ---: | ---: | ---: |
| troubleshooting | 2.58× (48/48) | 2.10× (47/48) | 1.92× (47/48) |
| workshop | 2.17× (46/48) | 1.68× (44/48) | 1.60× (45/48) |
| menu | 2.32× (48/48) | 1.83× (48/48) | 1.73× (47/48) |
| journal | 2.57× (48/48) | 1.95× (47/48) | 1.95× (48/48) |

Against P1, 3 of the 15 document medians for tokens were slower. The smallest ratio was 0.925× for display-preview. Against P1, 2 of the 15 document medians for HTML were slower. The smallest ratio was 0.832× for inspections. See [document-level wins, elapsed times, p95 and heap samples](results/README.md#eligible-comparisons-by-document).

### Isolated processes

[Driver](bench/isolated.mjs) · [Mixed samples](results/isolated.json) · [Local versions](results/isolated-local.json) · [Fence samples](results/isolated-fences.json)

The parent verifies every prefix before timing. A fresh child runs one engine across the entire input set. Six groups cover all six engine permutations, reversing the input order on alternate groups. A round consumes token counts from one original stream or three seeded streams per independent reply. Construction, closing and parity checks stay outside timing. Each child uses 16 warmups and 24 measured rounds per input. Natural GC is included. For each group we divide the control's median time by the candidate's median time. The tables report the median of those six ratios. Scheduling, host load and warmup differ across processes.

The mixed run covers 1,131 prefixes. The local comparison repeats all 1,267 prefixes in the suite, using P1 as the third engine. A value below 1.00× means the current build was slower. The ranges and win counts show how stable each comparison was.

| Input | vs P5 | Range vs P5 | vs VectoJS main | Range vs VectoJS main | Wins vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 1.14× | 1.00–1.33× | 3.38× | 2.92–4.02× | 6/6 |
| troubleshooting-16 | 0.95× | 0.87–1.10× | 2.28× | 2.12–2.51× | 6/6 |
| troubleshooting-80 | 0.94× | 0.79–1.02× | 2.01× | 1.68–2.14× | 6/6 |
| troubleshooting-192 | 0.94× | 0.84–1.01× | 1.65× | 1.33–1.85× | 6/6 |
| workshop-16 | 1.00× | 0.95–1.02× | 1.96× | 1.74–2.50× | 6/6 |
| workshop-80 | 0.99× | 0.95–1.08× | 1.47× | 1.41–1.53× | 6/6 |
| workshop-192 | 0.95× | 0.89–1.06× | 1.57× | 1.41–1.68× | 6/6 |
| menu-16 | 1.02× | 1.00–1.05× | 2.17× | 1.90–2.41× | 6/6 |
| menu-80 | 1.00× | 0.90–1.23× | 1.70× | 1.64–2.15× | 6/6 |
| menu-192 | 0.98× | 0.79–1.02× | 1.50× | 1.43–1.54× | 6/6 |
| journal-16 | 1.07× | 1.01–1.11× | 2.51× | 2.39–2.58× | 6/6 |
| journal-80 | 1.00× | 0.85–1.11× | 1.75× | 1.74–1.78× | 6/6 |
| journal-192 | 1.01× | 1.00–1.17× | 1.84× | 1.71–1.97× | 6/6 |

| Input | vs P2 | Range vs P2 | vs P1 | Range vs P1 | Wins vs P1 |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 1.40× | 1.23–1.49× | 3.24× | 2.46–3.40× | 6/6 |
| table-500 | 1.43× | 1.12–1.61× | 1.42× | 1.20–1.77× | 6/6 |
| table-random-200 | 1.63× | 1.36–1.98× | 1.46× | 0.97–1.61× | 5/6 |
| plain-long | 1.07× | 1.00–1.62× | 1.04× | 0.96–1.08× | 5/6 |
| rich-long | 1.01× | 0.66–1.09× | 5.14× | 3.78–6.45× | 6/6 |
| fence-long | 3.28× | 2.06–4.96× | 2.82× | 1.96–3.73× | 6/6 |
| late-defs | 1.04× | 1.03–1.12× | 1.63× | 1.37–1.70× | 6/6 |
| short-paragraphs | 0.91× | 0.75–1.01× | 0.91× | 0.68–1.07× | 2/6 |
| cue-review | 1.04× | 1.00–1.10× | 1.14× | 1.05–1.24× | 6/6 |
| last-bus | 0.99× | 0.70–1.16× | 1.41× | 0.91–1.65× | 5/6 |
| transfer-guide | 0.93× | 0.78–0.99× | 1.54× | 1.29–1.61× | 6/6 |
| departure-board | 1.76× | 1.60–1.95× | 1.77× | 1.43–2.21× | 6/6 |
| dispatch-log | 0.74× | 0.62–1.10× | 0.93× | 0.80–1.36× | 3/6 |
| display-preview | 1.24× | 1.10–1.37× | 1.58× | 1.18–1.95× | 6/6 |
| inspections | 1.25× | 1.18–1.31× | 1.42× | 1.36–1.55× | 6/6 |

### Changes since P5

[All 24 isolated comparisons, individual wins and list reuse](results/phase.md) · [Raw samples](results/isolated-phase.json) · [P5](https://github.com/himself65/marked-incremental/tree/58f0f299f8e957d53a297ae57c6c82f4e2f422f2)

The phase run uses the same six orders, the 15 suite inputs, four fence examples, two alternate splits and three task lists. P6 and P5 matched all 2,101 full prefixes. The VectoJS snapshot had one mismatch on the last write of `refs`, excluding that document. In this run P6 had lower medians on 18/24 inputs vs P5 and 23/23 eligible inputs vs VectoJS. Inputs with two schedules count twice. The earlier P2 comparisons used separate processes.

| Input | P5 → P6 block calls | P5 → P6 units | vs P5 | Range vs P5 | vs VectoJS |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 8 → 8 | 552 → 552 | 1.02× | 0.87–1.06× | 3.96× |
| table-500 | 1 → 1 | 403 → 403 | 1.09× | 0.98–1.27× | 165.02× |
| table-random-200 | 3 → 3 | 321 → 321 | 1.26× | 1.08–1.59× | 134.62× |
| fence-long | 0 → 0 | 0 → 0 | 1.02× | 0.93–1.06× | 46.03× |
| js | 0 → 0 | 0 → 0 | 1.04× | 0.97–1.28× | 24.75× |
| docs | 0 → 0 | 0 → 0 | 1.05× | 0.98–1.12× | 22.56× |
| types | 3 → 2 | 11,782 → 5,938 | 1.03× | 0.98–1.08× | 11.03× |
| refs | 2 → 2 | 2,465 → 2,465 | 1.02× | 0.94–1.06× | — |
| checklist | 16 → 16 | 555 → 555 | 1.01× | 0.96–1.14× | 15.68× |
| loose | 16 → 16 | 504 → 504 | 0.91× | 0.68–1.34× | 17.28× |
| nested | 81 → 81 | 16,902 → 16,902 | 1.01× | 0.93–1.07× | 8.72× |

In the 13-input reply comparison, P5 time divided by P6 time on mixed Markdown was 1.140×. With 24 inputs it was 1.018×. Execution order, warmup history and host load differ. On the 24-input track P6 did not beat P5 for short-paragraphs, transfer-guide, dispatch-log, display-preview, inspections, loose.

P6 reads table fields up to the header width and caches formatted cells per open table, keyed by alignment and text. A line beginning with a pipe can skip the table probe under the [documented constraints](proofs/README.md). A closing code fence at the end of a write is provisional until later text settles the line. A single-line paragraph that starts with a complete strong label followed by a space can keep that token and update the suffix. Block-lexer input counts exclude local scanning, token construction and caching.

After review we also [fixed recovery and retained slices](https://github.com/himself65/marked-incremental/commit/53671004ea14261539c69c74b31fafaecc3f6e02). A thrown lex triggers exactly one fresh read at the next write. A real reference marker can independently require further recovery. A committed code token whose markers all have local unescaped brackets can be skipped during the recovery check. The [Lean models and executable checks](proofs/README.md) spell out those preconditions.

### Unmodified package READMEs

[Protocol](bench/readmes.md) · [Each document, CPU, p95, work and losses](results/readmes.md) · [Raw timings](results/readmes.json)

The ten package documents and twelve variants of a single Biome README yielded 2,190 prefixes. We used the first audit to locate excessive work around images, linked images and indented definitions. These documents now form a regression set. The paired medians beat VectoJS main on 10/10 eligible package READMEs and 12/12 variants of the Biome document. No package median favored VectoJS. No Biome median favored VectoJS.


For React the number of block calls changed from 7 to 0. For React DOM it changed from 2 to 0. Only P6 and VectoJS were timed here. The candidate's write p95 was lower on 22 of 22 eligible streams.

### Additional package READMEs

[Selection and timing](bench/unseen.md) · [Every comparison, losses, CPU and p95](results/unseen.md) · [Raw samples](results/unseen.json)

These 19 package files were selected before optimizing on them. Each file is replayed three times with different target chunk sizes and seeds. This gives 57 schedules across 9,397 prefixes. They are developer documentation from the same dependency graph. Treat them as a regression suite for future revisions. Each cell counts strict wins over eligible schedules. The p95 column compares individual write latency and the wall column compares the median paired elapsed ratio for a whole stream.

| Target units | Wall vs P5 | p95 vs P5 | Wall vs VectoJS | p95 vs VectoJS |
| --- | ---: | ---: | ---: | ---: |
| 16 | 17/19 | 10/19 | 16/19 | 14/19 |
| 80 | 13/19 | 13/19 | 16/19 | 11/19 |
| 192 | 18/19 | 12/19 | 16/19 | 13/19 |
| All | 48/57 | 35/57 | 48/57 | 38/57 |

The candidate lost nine of 57 paired comparisons against VectoJS. `yaml` and `csstype` were slower on all three schedules, `cac` on the two larger targets and `mnemonist` on the smallest target. At target 16, `yaml` reprocessed the entire source on all 391 writes. Its initial heading contains an HTML anchor, so the conservative link-state guard prevented committing that block. On `csstype`, code inside lists contains TypeScript index signatures. The new local label check applies only to top-level code tokens. The 16-unit schedule recorded 147 full passes and 147 reference recoveries. These are opportunities for subsequent work. The same 19 documents are no longer a blind set.

### Additional projects and retained heap

Each row excludes any document with a mismatching prefix. The payload-only MangoStudio diagnostic omits links on the upstream side and is excluded from this table.

| Implementation and output | Exact prefixes | Faster candidate medians | Candidate did not win |
| --- | ---: | ---: | --- |
| [Iris, adapted tokens](results/iris.md) | 1267/1,267 | 15/15 | — |
| [MangoStudio, adapted tokens](results/mango.md) | 1267/1,267 | 15/15 | — |
| [MangoStudio, HTML](results/mango.md) | 1267/1,267 | 15/15 | — |
| [Neutralino Python, HTML from deltas](results/neutralino.md) | 1201/1,267 | 13/13 | — |

[Retained heap and block work](results/retained.md) compares the build before review, this build and stock Marked on 64 KiB streams sent in 24-unit chunks. These single cold runs measure heap with the latest snapshot alive after forced GC. They are separate from warmed speed comparisons. The driver checks every intermediate length and complete final output. Equal lengths alone do not prove prefix parity.

### Code fences and cross-block definitions

The fence run uses the same isolated procedure with seeded boundaries targeting 48 UTF-16 units. `js` emits JavaScript template literals. `docs` encloses ordinary code examples inside a four-backtick fence. `types` has a closed link before a TypeScript fence and repeated index signatures. `refs` completes a reference label that began before a fence. The current build and P2 must agree with stock Marked at every update. A mismatch in the third arm excludes the speedup on that document.

| Input | Writes | Block calls P2 → current | Recoveries P2 → current | vs P2 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: |
| js | 135 | 135 → 0 | 0 → 0 | 25.73× | 20.83× |
| docs | 114 | 114 → 0 | 0 → 0 | 18.62× | 18.23× |
| types | 123 | 122 → 2 | 122 → 2 | 13.24× | 10.68× |
| refs | 52 | 2 → 2 | 1 → 1 | 0.96× | — |

The guard tracks short runs across writes. A full run outside the exact close path delegates to Marked even in the middle of a line. A bracket before the fence can still force full recovery. On `refs`, VectoJS matched 51 of 52 prefixes. The last write returned a paragraph and code block where the full parser had a definition. A minimal reproduction uses the two chunks `"[a\n\n~~~\nx"` and `"]: /p"`. The mismatch is specific to the pinned control.

These experiments measure selected implementations and output contracts. They exclude UI painting, DOM work, native text layout and mobile bridges. They cannot establish a global speed ranking.

[Marked discussion #4566](https://github.com/markedjs/marked/discussions/4566) · [Browser demo](demo/README.md)
