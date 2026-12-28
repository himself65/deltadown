# Reproducing the lexer comparison

[Measured results and raw data](results/README.md) · [Original inputs](fixtures/cases.ts) · [Additional inputs](fixtures/holdout.ts) · [Drivers](bench/arms.mjs)

## Streaming AI answers

For two revisions using Marked 18.4.4, see the [five-runtime replay](results/streaming-engines.md) and [paired samples](results/streaming-engines.json). Use this report for the current streaming changes. The older comparisons below use their own pinned grammar and baseline.

## What is compared

The historical comparison below is [P7 at d854db2](https://github.com/himself65/deltadown/tree/d854db2ec79c30f193406b3b11f487429763cd85). Use that checkout for the saved-run verification below. It installs with npm, so the commands here and in `bench/` say `npm`. The current repository uses pnpm. Later parser changes are under review and have no new timed recording.

[The P7 library revision](https://github.com/himself65/deltadown/tree/32f954a035b61190471e5424b77833f93375ab31) was frozen before the first run on [14 non-README documents](results/other-docs.md). On each prefix the contract is the complete stock Marked 18.1.2 token graph including links or, in the HTML track, the exact Marked string. Controls must match every prefix to qualify for a comparison. The separate [other outputs](results/grammars.md) diagnostics include Incremark with two engines, streaming-markdown events and MD4C compiled to Wasm. They have different grammars or return different information.

## Run from a fresh checkout

Run `npm ci` in the root of the repository, and the scripts in `packages/deltadown`.

Use a full Git checkout so setup can read P1 at `bc84fdf`, P2 at `7b89759`, P6 at `33aed7c` and the pre-fix P6 build at `d8692f4`. Use Node 26.15.1 for the recorded environment. The adapters use Node's built-in TypeScript support. The reference and common-engine controls use the locked Marked 18.1.2 dependency. The separate Flowdown native HTML comparison runs its own engine. No registry installation of this prototype is necessary.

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
npm run bench:other
npm run bench:webagent
npm run bench:iris
npm run bench:mango
npm run bench:retained
npm run bench:neutralino
npm run bench:grammars
node bench/latency.mjs
```

The first three test runs are offline after installation. The extended run also covers table interruptions, escaped pipes and split Unicode across 10,094 targeted streams. Another 20,128 streams check 101,500 list prefixes against full token snapshots and HTML, including task markers, trailing spaces, changes in indentation and late definitions. The paragraph suite checks 40,566 prefixes of 10,042 streams, including blank-line transitions, earlier snapshot immutability and HTML. The span suite checks tokens, HTML and old snapshots at 31,543 prefixes of 10,024 streams. The definition suite adds 1,618 checks from 245 streams, including nested quotes, lists, incomplete titles and duplicate definitions. The task edge suite adds 8,318 prefixes across 545 streams. The stress run uses a second generator with 800,000 streams and 2.6 million prefix checks. It also checks that later writes left older snapshots intact. The spec test downloads two [pinned Marked inputs](https://github.com/markedjs/marked/tree/5beecae42b0beb07eaccc3a732560f56867a8301/test/specs/gfm) and checks their digests. For each example it compares every character prefix, with and without a preceding heading and with a trailing paragraph. It checks Marked token equivalence under GFM. The expected HTML in those fixtures is outside the test.

The optional [guard sensitivity check](bench/check-guards.mjs) builds the library in temporary directories. The unmodified build passed 36 assertions from [review regressions](test/review-regressions.test.ts) and [block and reference guards](test/narrow-rules.test.ts). Each of 40 isolated changes that removed or weakened a guard failed its corresponding assertion. A build or harness error is reported separately. Edits that change the source spelling may require updating the mutations.

The benchmark setup downloads fixed upstream snapshots and license files into ignored directories. Source digests are verified before the adapters run. The benchmark scripts do not ship in the library package. Recompute only the report with `npm run bench:report`. To try a shorter smoke run set `ROUNDS=1` before running `npm run bench:all`. The full benchmark replaces the local results for all cases. The memory, token, phase and HTML reporting scripts verify the library and fixture fingerprints. Rebuild the library after source edits. The separate `bench:mixed` command always runs at full length and writes both `results/mixed.json` and `results/tails.json`.

## Streaming UI regression checks

The [cross-engine suite](bench/engines/README.md) compares two revisions on Node, WebKit, Firefox, JavaScriptCore and Hermes. It checks complete token graphs and HTML before timing. Use the same installed Marked peer for both revisions. The full-lex compatibility path is excluded from speed comparisons.

`pnpm run test:bound` checks the **per-write block input** budget. Let N be the number of UTF-16 units in the complete prefix after normalizing CRLF and CR to LF. Each write sends at most **2N units to the block entry point** `Lexer.lex`, measured by the increase in `stats.lexUnits`. A rejected speculative suffix leaves room for one final fallback.

This bounds block input only. Table probes, tab expansion, recursive inline work, snapshot copying, HTML generation and rendering add separate costs. Repeated writes can still do quadratic cumulative work.

`pnpm run test:growth` measures **cumulative work** on 57 [synthetic AI reply patterns](bench/ai-shapes/patterns.mjs). For each pattern it streams 2,048 and 8,192 UTF-16 units in chunks of 16. It checks the full token graph, link dictionary and HTML against stock Marked after every write, for 36,480 prefixes in all.

The [runner](bench/ai-shapes/growth.mjs) sums the lengths passed to `Lexer.lex` and `Lexer.inlineTokens`, including recursive inline calls, during token streaming only. It divides by document length. This excludes local scans, copies, inline shortcuts, the HTML replay and the oracle. Zero means those two entry points received no input. The metric cannot predict elapsed time or prove asymptotic complexity.

A pattern fails when its 8,192-unit ratio is at least 6 and strictly greater than 1.5 times its 2,048-unit ratio. CI runs the same command and requires all 57 patterns to pass every parity and growth check. After building, use `node bench/ai-shapes/growth.mjs --json` to print the measurements for every pattern.

Run `node bench/ai-shapes/growth.mjs hostile` separately to report growth on 116 diagnostic patterns. This group skips prefix parity checks and reports threshold violations without failing the run. Some inputs can exhaust the stock parser.

## Verifying the saved token runs

To check the committed token recording without retiming, install from the lockfile in a full checkout, then run the following on the recorded Node version.

```sh
npm run bench:setup
node bench/baselines/previous.mjs --p2
node bench/baselines/previous.mjs --p6
npm run bench:verify
```

The [recording manifest](results/recording.json) identifies the bundled library, fixture schedule, Marked, older builds, ten-arm drivers and controls, isolated tracks, README and other documentation drivers and raw token files. A modified adapter or a stale control build fails verification. The verifier also rechecks the 1.20× threshold, phase counters and all three public document sets. A fresh measurement will change the raw files. Create a new manifest with `node bench/recording.mjs --record` only after a complete rerun in a clean checkout. The manifest checks file consistency. It cannot attest how a timing was collected. HTML, heap samples and separate full-source comparisons have their own checks and are outside this token manifest.

## Which comparisons are meaningful?

| Arm          | Contract                                                                                                                                                                                                      |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| full         | Stock `marked.lexer` on the complete prefix                                                                                                                                                                   |
| previous | The [pre-optimization build](https://github.com/himself65/deltadown/commit/bc84fdff0a9c0bed57b880753447e4c622f13448) extracted from Git and rebuilt with the same tsdown version and installed Marked |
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

[19 additional package READMEs](results/unseen.md) · [P7 vs P6](results/phase.md) · [Unmodified package READMEs](results/readmes.md) · [Earlier P2 report](https://github.com/himself65/deltadown/blob/7b89759a93111d5c22c916bbcf26a1d8435ccc26/BENCHMARK.md#mixed-markdown) · [All 15 documents](results/README.md) · [Full-source comparisons](results/cross-project.md)

We pinned [P1 at bc84fdf](https://github.com/himself65/deltadown/tree/bc84fdff0a9c0bed57b880753447e4c622f13448), P2 at 7b89759, P6 at 33aed7c and [VectoJS main at 571430d](bench/baselines/vecto-hawk.md). P1 is the previous version in the ten-arm benchmark. The isolated process tests compare P2 and P6 directly with this build. This is a shared machine. Timings from separate runs have different load and warmup histories.

**Target.** The median paired ratio of VectoJS main time to our time must exceed 1.20 on the original 61 updates in the full suite and separately in each of six fresh processes. Each process keeps the same two warmups, ten implementations, forced GC, per-write timers and 20 measured rounds. Run `npm run bench:target` on the recorded results after building. The check compares unrounded medians and verifies that the bundle and input fingerprints agree. A ratio of 1.20 means 16.7% less elapsed time.

| Full tokens | Median ms per stream | CPU ms | Write p95 µs | Speedup | Wins |
| --- | ---: | ---: | ---: | ---: | ---: |
| Current | 0.310 | 1.117 | 24.08 | — | — |
| P1 | 0.675 | 1.562 | 24.04 | 2.05× | 20/20 |
| VectoJS main | 0.695 | 2.061 | 22.83 | 1.99× | 20/20 |
| VectoJS PR 338 | 0.649 | 1.528 | 22.08 | 1.88× | 20/20 |
| Stock Marked | 6.936 | 9.924 | 218.75 | 20.95× | 20/20 |

The six process medians were 1.753×, 2.011×, 2.132×, 2.147×, 2.116×, 2.139×. Of 120 paired rounds, 118 favored this library and 116 cleared 1.20×. The target covers the medians on one input. It cannot guarantee individual writes or other machines.

[Write latency by input position](results/latency.md) traces the slowest updates back to their offsets. On this run, 50 of the 62 samples reaching the candidate p95 came from writes 10, 11 and 26. These writes introduce a partial table header, finish the first table, and move from a later table into prose. The measurements include the engine and runtime together. They cannot attribute those delays to one function.

### Work per stream

The mixed fixture sent 552 UTF-16 units to Marked in 8 block calls, with no direct inline calls. P1 sent 4,401 units in 57 block calls and 1,360 more in 19 direct inline calls. Within the current block passes, 32 literal and 0 formatted inline jobs completed locally. The current build retained 98 of 112 unchanged inline children. These counters omit local scans and allocations. Timing includes them.

The small scanner accepts simple paragraphs, ATX headings, quotes, simple task lists, link and image runs, code fences and self-contained inline formatting. It keeps incomplete spans tentative. New definitions can require revisiting earlier inline inputs or the whole source. [Lean models](proofs/README.md) cover partitioning, reuse and conditional equivalence. The TypeScript implementation is checked separately against Marked including all 1,267 prefixes for tokens, links and HTML.

| Input | P1 block units | Current block units | Direct inline units | Rebindings / recoveries | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| late-defs | 20,532 | 8,616 | 4,221 | 2/2 | 1.28× | 1.26× |
| transfer-guide | 27,718 | 6,465 | 10,226 | 10/12 | 1.01× | 4.19× |

### Sensitivity to warmup and chunk size

[Reproduction driver](bench/mixed.mjs) · [Raw paired samples](results/mixed.json)

The first row repeats the original ten-arm procedure in six fresh processes. The remaining rows use four full-token implementations in a single warm process with natural GC. Each sequence has eight warmups and sixteen measured rounds in rotating order. Each batch times four fresh streams, or two above 100 writes. Stream construction and parity checks stay outside timing. Several conditions change together, so the difference cannot be attributed to JIT or GC alone.

Each target size uses six seeded schedules without hints, sampling between half and one-and-a-half times the target UTF-16 units. The last chunk can be shorter. Every implementation is checked against stock Marked at each prefix. Ranges show six run medians.

| Schedule | vs P1 | vs VectoJS PR | vs VectoJS main | Range vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original · ten arms | 1.68× | 2.03× | 2.09× | 1.75–2.15× | 118/120 |
| Original · warm | 3.19× | 4.16× | 3.98× | 3.41–4.79× | 96/96 |
| 8 units · warm | 2.28× | 4.68× | 4.76× | 4.42–5.32× | 96/96 |
| 16 units · warm | 2.36× | 4.05× | 4.20× | 3.73–4.41× | 96/96 |
| 32 units · warm | 2.66× | 4.05× | 4.18× | 3.36–4.36× | 96/96 |
| 64 units · warm | 2.94× | 3.86× | 3.93× | 3.54–4.68× | 95/96 |
| 80 units · warm | 2.53× | 3.23× | 3.36× | 3.17–3.63× | 94/96 |
| 128 units · warm | 2.75× | 3.41× | 3.60× | 3.22–4.35× | 95/96 |
| 256 units · warm | 2.52× | 2.78× | 2.89× | 2.59–3.31× | 92/96 |

### Long lines

[Raw timings](results/tails.json) · [Run before these two additional paths](https://github.com/himself65/deltadown/blob/4e1d99d340c2fe7e4b766ce2105101683b75ede9/BENCHMARK.md#mixed-markdown)

After the mixed benchmark, the same warm driver streams a literal ATX heading and a paragraph with one still-open strong delimiter. Each ends with a closer. The six seeded schedules target 32 UTF-16 units per write. The driver checks complete tokens at each prefix, then measures 16 rounds per schedule.

| Input | UTF-16 units | Prefixes | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: |
| heading | 4,230 | 803 | 62.90× | 65.55× |
| unfinished | 4,232 | 803 | 124.95× | 123.72× |

A heading can defer trailing spaces until the next word arrives. A single unmatched marker in an otherwise literal run can stay text while the append contains no potential closer or other markup. The closing write goes back through tokenization. These are favorable cases for repeated appends to one long line. Consumers that read the entire accumulated string at every write also pay to traverse it.

### Different documents

[Independent inputs](bench/replies.mjs) · [Driver](bench/independent.mjs) · [Raw timings](results/independent.json)

Four synthetic replies were written separately from the original fixtures. They became regression tests when we profiled the workshop input. Three seeded schedules at each target chunk size yield 1,070 prefixes. Both implementations passed every full-token comparison. One warm process alternates order, consumes the length of each result and includes natural GC. Six warmups precede 16 timed rounds per schedule with four streams per batch. Each cell gives the median speedup vs VectoJS main and wins out of 48 pairs.

| Reply | 16 units | 80 units | 192 units |
| --- | ---: | ---: | ---: |
| troubleshooting | 2.53× (48/48) | 2.08× (48/48) | 1.95× (48/48) |
| workshop | 2.17× (48/48) | 1.71× (46/48) | 1.64× (45/48) |
| menu | 1.93× (45/48) | 1.51× (38/48) | 1.34× (31/48) |
| journal | 2.33× (42/48) | 1.59× (36/48) | 1.75× (40/48) |

Against P1, 4 of the 15 document medians for tokens were slower. The smallest ratio was 0.870× for display-preview. Against P1, 5 of the 15 document medians for HTML were slower. The smallest ratio was 0.823× for inspections. See [document-level wins, elapsed times, p95 and heap samples](results/README.md#eligible-comparisons-by-document).

### Isolated processes

[Driver](bench/isolated.mjs) · [Mixed samples](results/isolated.json) · [Local versions](results/isolated-local.json) · [Fence samples](results/isolated-fences.json)

The parent verifies every prefix before timing. A fresh child runs one engine across the entire input set. Six groups cover all six engine permutations, reversing the input order on alternate groups. A round consumes token counts from one original stream or three seeded streams per independent reply. Construction, closing and parity checks stay outside timing. Each child uses 16 warmups and 24 measured rounds per input. Natural GC is included. For each group we divide the control's median time by the candidate's median time. The tables report the median of those six ratios. Scheduling, host load and warmup differ across processes.

The mixed run covers 1,131 prefixes. The local comparison repeats all 1,267 prefixes in the suite, using P1 as the third engine. A value below 1.00× means the current build was slower. The ranges and win counts show how stable each comparison was.

| Input | vs P6 | Range vs P6 | vs VectoJS main | Range vs VectoJS main | Wins vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 1.03× | 0.79–1.95× | 3.36× | 2.73–3.80× | 6/6 |
| troubleshooting-16 | 1.00× | 0.90–1.30× | 2.33× | 1.93–3.66× | 6/6 |
| troubleshooting-80 | 1.02× | 0.89–1.08× | 2.18× | 1.63–5.10× | 6/6 |
| troubleshooting-192 | 1.06× | 0.84–1.31× | 1.84× | 1.28–3.57× | 6/6 |
| workshop-16 | 0.99× | 0.72–1.30× | 2.12× | 1.76–2.87× | 6/6 |
| workshop-80 | 1.08× | 0.90–1.63× | 1.76× | 1.57–1.94× | 6/6 |
| workshop-192 | 1.01× | 0.96–1.16× | 1.84× | 1.65–4.35× | 6/6 |
| menu-16 | 1.12× | 0.96–1.75× | 2.29× | 2.03–2.87× | 6/6 |
| menu-80 | 1.34× | 1.00–1.44× | 1.98× | 1.75–2.36× | 6/6 |
| menu-192 | 1.10× | 0.93–1.96× | 1.52× | 1.44–1.79× | 6/6 |
| journal-16 | 1.07× | 0.90–1.38× | 2.66× | 2.32–3.25× | 6/6 |
| journal-80 | 1.04× | 0.88–1.78× | 1.79× | 1.57–2.28× | 6/6 |
| journal-192 | 1.01× | 0.61–1.68× | 1.85× | 0.58–2.31× | 5/6 |

| Input | vs P2 | Range vs P2 | vs P1 | Range vs P1 | Wins vs P1 |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 1.26× | 1.16–1.40× | 2.59× | 2.14–3.23× | 6/6 |
| table-500 | 1.34× | 0.90–1.63× | 1.46× | 0.94–2.04× | 5/6 |
| table-random-200 | 1.35× | 1.04–2.33× | 1.30× | 1.16–1.65× | 6/6 |
| plain-long | 0.96× | 0.90–1.21× | 1.05× | 0.92–1.13× | 5/6 |
| rich-long | 0.98× | 0.67–1.01× | 4.44× | 3.19–5.95× | 6/6 |
| fence-long | 2.74× | 1.97–4.37× | 2.44× | 1.86–3.36× | 6/6 |
| late-defs | 1.01× | 0.90–1.13× | 1.51× | 1.43–1.61× | 6/6 |
| short-paragraphs | 0.95× | 0.83–1.15× | 1.02× | 0.80–1.15× | 3/6 |
| cue-review | 1.04× | 0.90–1.19× | 1.11× | 0.96–1.18× | 5/6 |
| last-bus | 1.81× | 1.13–2.21× | 2.44× | 1.42–2.90× | 6/6 |
| transfer-guide | 0.90× | 0.81–1.00× | 1.49× | 1.23–1.72× | 6/6 |
| departure-board | 1.76× | 1.46–1.97× | 1.64× | 1.34–2.06× | 6/6 |
| dispatch-log | 0.88× | 0.60–1.12× | 0.98× | 0.54–1.38× | 3/6 |
| display-preview | 1.20× | 0.79–1.47× | 1.41× | 0.92–2.16× | 5/6 |
| inspections | 1.20× | 0.94–1.39× | 1.29× | 1.02–1.42× | 6/6 |

### Changes since P6

[All 24 isolated comparisons, individual wins and list reuse](results/phase.md) · [Raw samples](results/isolated-phase.json) · [P6](https://github.com/himself65/deltadown/tree/33aed7c96eb19a724b24493b14f76c40082588ee)

The phase run uses the same six orders, the 15 suite inputs, four fence examples, two alternate splits and three task lists. P7 and P6 matched all 2,101 full prefixes. The VectoJS snapshot had one mismatch on the last write of `refs`, excluding that document. In this run P7 had lower medians on 14/24 inputs vs P6 and 23/23 eligible inputs vs VectoJS. Inputs with two schedules count twice. The earlier P2 comparisons used separate processes.

| Input | P6 → P7 block calls | P6 → P7 units | vs P6 | Range vs P6 | vs VectoJS |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 8 → 8 | 552 → 552 | 0.96× | 0.82–1.26× | 3.91× |
| table-500 | 1 → 1 | 403 → 403 | 1.03× | 1.01–1.07× | 174.53× |
| table-random-200 | 3 → 3 | 321 → 321 | 1.02× | 0.92–1.28× | 131.09× |
| fence-long | 0 → 0 | 0 → 0 | 1.00× | 0.84–1.09× | 54.38× |
| js | 0 → 0 | 0 → 0 | 1.02× | 0.86–1.05× | 23.85× |
| docs | 0 → 0 | 0 → 0 | 1.00× | 0.85–1.07× | 21.91× |
| types | 2 → 0 | 5,938 → 0 | 0.86× | 0.68–0.96× | 10.09× |
| refs | 2 → 2 | 2,465 → 2,465 | 0.71× | 0.62–0.77× | — |
| checklist | 16 → 16 | 555 → 555 | 1.15× | 0.62–1.19× | 15.74× |
| loose | 16 → 16 | 504 → 504 | 1.04× | 0.83–1.07× | 17.13× |
| nested | 81 → 81 | 16,902 → 16,902 | 0.99× | 0.82–1.09× | 8.83× |

In the 13-input reply comparison, P6 time divided by P7 time on mixed Markdown was 1.028×. With 24 inputs it was 0.960×. Execution order, warmup history and host load differ. On the 24-input track P7 did not beat P6 for mixed-gfm, late-defs, short-paragraphs, cue-review, transfer-guide, departure-board, docs, types, refs, nested.

P7 keeps completed siblings when the list remains tight or loose. An existing blank gap can establish that new items must be loose. The implementation also recognizes completed ATX headings, horizontal rules and list boundaries earlier. It checks whether a colon can actually end a reference label and whether fenced code inside a list accounts for every marker. Link labels restore the surrounding anchor state. Lazy quotes and changes to the link dictionary can require a full pass. The [Lean models](proofs/README.md) state their grammar assumptions. Runtime work counters exclude local scans and token construction.

P7 keeps the earlier [recovery and retained slice fixes](https://github.com/himself65/deltadown/commit/53671004ea14261539c69c74b31fafaecc3f6e02). A thrown lex triggers exactly one fresh read at the next write. A real reference marker can independently require further recovery. A committed code token whose markers all have local unescaped brackets can be skipped during the recovery check. The [Lean models and executable checks](proofs/README.md) spell out those preconditions.

### Unmodified package READMEs

[Protocol](bench/readmes.md) · [Each document, CPU, p95, work and losses](results/readmes.md) · [Raw timings](results/readmes.json)

The ten package documents and twelve variants of a single Biome README yielded 2,190 prefixes. We used the first audit to locate excessive work around images, linked images and indented definitions. These documents now form a regression set. The paired medians beat VectoJS main on 10/10 eligible package READMEs and 12/12 variants of the Biome document. No package median favored VectoJS. No Biome median favored VectoJS.


Both versions handled the React and React DOM files without a block lexer call. Only P7 and VectoJS were timed here. The candidate's write p95 was lower on 22 of 22 eligible streams.

### Additional package READMEs

[Selection and timing](bench/unseen.md) · [Every comparison, losses, CPU and p95](results/unseen.md) · [Raw samples](results/unseen.json)

These 19 package files informed P7 changes. They are a regression set. Each file is replayed three times with different target chunk sizes and seeds. This gives 57 schedules across 9,397 prefixes. They are developer documentation from the same dependency graph. Treat them as a regression suite for future revisions. Each cell counts strict wins over eligible schedules. The p95 column compares individual write latency and the wall column compares the median paired elapsed ratio for a whole stream.

| Target units | Wall vs P6 | p95 vs P6 | Wall vs VectoJS | p95 vs VectoJS |
| --- | ---: | ---: | ---: | ---: |
| 16 | 15/19 | 15/19 | 19/19 | 19/19 |
| 80 | 13/19 | 12/19 | 19/19 | 18/19 |
| 192 | 10/19 | 14/19 | 18/19 | 18/19 |
| All | 38/57 | 41/57 | 56/57 | 55/57 |

Schedules that tied or lost to VectoJS included empathic @ 192 (0.949×). The P6 run had nine losses in this set. Its largest regressions included `yaml` and `csstype`. The following comparison uses the original schedules and an independently rebuilt P6.

| Document at 16 units | Block input P6 → P7 | Full passes P6 → P7 | vs P6 | vs VectoJS |
| --- | ---: | ---: | ---: | ---: |
| mnemonist | 65,393 → 11,764 | 10 → 10 | 2.61× | 2.56× |
| yaml | 1,231,952 → 27,438 | 391 → 11 | 27.11× | 2.04× |
| csstype | 1,461,748 → 108,987 | 147 → 0 | 7.32× | 1.60× |
| cac | 81,883 → 22,871 | 12 → 11 | 1.94× | 2.20× |

### Package documentation beyond READMEs

[Selection](bench/other-docs.md) · [Per-file results](results/other-docs.md) · [All measurements](results/other-docs.json)

The 14 files span seven upstream repositories and 5,995 prefixes. Selection used package metadata, file names and sizes. No document was parsed or timed until the library was frozen. Five upstream projects overlap with the earlier README sets. Files from a single npm dependency tree do not represent a population of chat responses. The three schedules for the same document are related observations.

| Target units | Wall vs P6 | p95 vs P6 | Wall vs VectoJS | p95 vs VectoJS |
| --- | ---: | ---: | ---: | ---: |
| 16 | 11/14 | 11/14 | 13/14 | 9/14 |
| 80 | 8/14 | 11/14 | 13/14 | 11/14 |
| 192 | 9/14 | 9/14 | 13/14 | 6/14 |
| All | 28/42 | 31/42 | 39/42 | 26/42 |

Schedules that tied or lost to VectoJS included marked/man/marked.1.md @ 16 (0.887×), marked/man/marked.1.md @ 80 (0.991×), marked/man/marked.1.md @ 192 (0.986×). All three wall losses are on the same manual. For 16-unit chunks its 12-item options list accounted for 28,387 of 31,191 UTF-16 units passed to the block lexer. The bodies begin with option flags, outside the current set of reusable sibling starts. This identifies repeated work without attributing the entire timing difference to it. The per-file report includes all latency losses and excluded controls.


### Other output contracts

[Wall time, CPU, p95 and closing time](results/grammars.md) · [Engine versions and checks](bench/baselines/grammars/README.md)

These six measurements include source assembly and finalization. The event renderer counts callbacks without materializing a tree. The two Incremark configurations emit mdast. MD4C regenerates complete HTML from the current source with its own heading anchors. Counts check that each engine produced output on the recorded schedule. Only the two Marked 18.1.2 paths require exact stock output on all prefixes. Compare these numbers within their stated contracts.

In this separate run, streaming-markdown emitted events in less time than complete token snapshots took for `late-defs`, `last-bus`, `transfer-guide` and `inspections`. Incremark's default AST builder was faster on `transfer-guide`. MD4C returned HTML faster than the Marked extension on `late-defs` and `last-bus`. MD4C's HTML differed on 1,112 of 1,267 updates. The separate event and AST counters do not test semantic agreement. The output obligation differs, so these observations carry no shared speed ranking.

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
| js | 135 | 135 → 0 | 0 → 0 | 26.63× | 22.23× |
| docs | 114 | 114 → 0 | 0 → 0 | 15.56× | 16.31× |
| types | 123 | 122 → 0 | 122 → 0 | 12.51× | 10.26× |
| refs | 52 | 2 → 2 | 1 → 1 | 0.73× | — |

The guard tracks short runs across writes. A full run outside the exact close path delegates to Marked even in the middle of a line. A bracket before the fence can still force full recovery. On `refs`, VectoJS matched 51 of 52 prefixes. The last write returned a paragraph and code block where the full parser had a definition. A minimal reproduction uses the two chunks `"[a\n\n~~~\nx"` and `"]: /p"`. The mismatch is specific to the pinned control.

These experiments measure selected implementations and output contracts. They exclude UI painting, DOM work, native text layout and mobile bridges. They cannot establish a global speed ranking.

[Marked discussion #4566](https://github.com/markedjs/marked/discussions/4566) · [Browser demo](../../apps/demo/README.md)
