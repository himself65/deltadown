# Reproducing the lexer comparison

[Measured results and raw data](results/README.md) · [Original inputs](fixtures/cases.ts) · [Additional inputs](fixtures/holdout.ts) · [Drivers](bench/arms.mjs)

## Run from a fresh checkout

Use a full Git checkout so setup can read P1 at `bc84fdf` and P2 at `7b89759`. Use Node 26.15.1 for the recorded environment. The adapters use Node's built-in TypeScript support. The reference and common-engine controls use the locked Marked 18.1.2 dependency. The separate Flowdown native HTML comparison runs its own engine. No registry installation of this prototype is necessary.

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
npm run bench:snapshots
npm run bench:isolated
```

The first three test runs are offline after installation. The extended run also covers table interruptions, escaped pipes and split Unicode across 10,094 targeted streams. Another 10,128 streams check lists against full token snapshots and HTML, including task markers, trailing spaces, changes in indentation and late definitions. The paragraph suite checks 40,566 prefixes of 10,042 streams, including blank-line transitions, earlier snapshot immutability and HTML. The span suite checks tokens, HTML and old snapshots at 31,543 prefixes of 10,024 streams. The definition suite adds 1,618 checks from 245 streams, including nested quotes, lists, incomplete titles and duplicate definitions. The stress run uses a second generator with 800,000 streams and 2.6 million prefix checks. It also checks that later writes left older snapshots intact. The spec test downloads two [pinned Marked inputs](https://github.com/markedjs/marked/tree/5beecae42b0beb07eaccc3a732560f56867a8301/test/specs/gfm) and checks their digests. For each example it compares every character prefix, with and without a preceding heading and with a trailing paragraph. It checks Marked token equivalence under GFM. The expected HTML in those fixtures is outside the test.

The benchmark setup downloads fixed upstream snapshots and license files into ignored directories. Source digests are verified before the adapters run. The benchmark scripts do not ship in the library package. Recompute only the report with `npm run bench:report`. To try a shorter smoke run set `ROUNDS=1` before running `npm run bench:all`. The full benchmark replaces the local results for all cases. The token and HTML reporting scripts verify the library and fixture fingerprints. Rebuild the library after source edits. The separate `bench:mixed` command always runs at full length and writes both `results/mixed.json` and `results/tails.json`.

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

[Eligibility and results](results/cross-project.md) · [Duya and Keryx](bench/baselines/extra.md) · [Flowdown](bench/baselines/flowdown.md) · [Lovia, OpenTUI and Svelte](bench/baselines/field.md)

`bench:snapshots` builds the library and runs the field, extra and Flowdown drivers in three separate processes. The [same timer](bench/snapshot.mjs) alternates pairs for 12 measured rounds after four warmups. Both implementations get the full source prefix, including for token updates. A document qualifies only if every result matches stock Marked. Duya retains its terminal sanitizer but omits its CJK plugin. Keryx receives the stock renderer. Flowdown's native parser and its block splitter with Marked are separate controls. See the linked method notes before comparing them.

## Procedure

1. Generate eight synthetic field-note documents and seven rail scenarios. The first six rail scenarios use different seeds and content, including CRLF, multilingual text, nested markup and references. All were used during validation. The seventh, `inspections`, was added specifically to measure a long nested list after profiling the short reply. All implementations get exactly the same strings in the same order. Uniform and deterministic weighted chunks can cut through lines, cells and escapes. No boundary hints go to the lexer.
2. Run the audit separately. Compare every result with a fresh full lex of that exact prefix, using Node's deep strict equality. Check array elements and the link dictionary independently. Check the final output after the optional close operation. For equal blocks, rows and inline spans in changing paragraphs at the same position in consecutive reference outputs, measure how often each implementation returns the same object. One row may count many times.
3. During the audit only, count calls to the shared `Lexer.prototype.lex` receiving the entire raw or normalized prefix. This includes the first update and a growing single block. Count UTF-16 input units, including repeated headers, direct inline calls for suffixes and cells, and probes to the stock GFM table rule. The synthetic five-unit recognition header counts each time. The stock lexer may do internal work beyond its measured input. Both literal and simple formatted writes can construct tokens without calling Marked. Local scans and allocations still take time. The probe cannot see the separate CLI module or calls to lower-level block tokenization. Work counts do not measure elapsed time.
4. Time the writes on the same Node process. Each case has two warmups for each arm followed by two complete rotations of ten positions, with reversed order in the second cycle. Each arm starts with a fresh stream and a forced GC outside timing. Cache-clearing, asynchronous factory setup and imports are outside timing. A check of the output length consumes each snapshot. No token serialization, deep comparisons, parser, DOM or UI work is included. Strings can remain lazy in V8, which especially benefits the single literal path.
5. Record wall time, process CPU and individual write latency. Process CPU includes concurrent runtime work such as garbage collection. Use the median of paired baseline/candidate wall ratios and report the pooled nearest-rank write p95. Time any close operation separately. Tiny timings are sensitive to overhead and host load. The machine was shared, and load varied substantially.
6. Measure heap separately in one fresh child process per case and arm. Sample V8 heap after each write, then force GC while keeping the final snapshot and stream alive. Report deltas from the empty stream after GC. A single cold sample includes initialization, can miss within-write allocations, and does not estimate total RSS or sustained memory use.
7. In a separate process compare stock `new Marked()`, the previous extension and the current extension. Every prefix must yield the exact stock HTML. Time synchronous `parse(sourceSoFar)` and the UTF-8 byte length of the result, with three warmups and 12 measured rounds, alternating direction every three rounds. Inputs are prepared in advance. Natural GC is included. This measures the full-source hook and HTML creation, independently of any DOM, React or other rendering work.

## Mixed Markdown

[Earlier P2 report](https://github.com/himself65/marked-incremental/blob/7b89759a93111d5c22c916bbcf26a1d8435ccc26/BENCHMARK.md#mixed-markdown) · [All 15 documents](results/README.md) · [Full-source comparisons](results/cross-project.md)

We pinned [P1 at bc84fdf](https://github.com/himself65/marked-incremental/tree/bc84fdff0a9c0bed57b880753447e4c622f13448), P2 at 7b89759 and [VectoJS main at 571430d](bench/baselines/vecto-hawk.md). P1 is the previous version in the ten-arm benchmark. The isolated process tests compare P2 directly with this build. This is a shared machine. Timings from separate runs have different load and warmup histories.

**Target.** The median paired ratio of VectoJS main time to our time must exceed 1.20 on the original 61 updates in the full suite and separately in each of six fresh processes. Each process keeps the same two warmups, ten implementations, forced GC, per-write timers and 20 measured rounds. Run `npm run bench:target` on the recorded results after building. The check compares unrounded medians and verifies that the bundle and input fingerprints agree. A ratio of 1.20 means 16.7% less elapsed time.

| Full tokens | Median ms per stream | CPU ms | Write p95 µs | Speedup | Wins |
| --- | ---: | ---: | ---: | ---: | ---: |
| Current | 0.971 | 2.586 | 50.21 | — | — |
| P1 | 1.654 | 3.590 | 66.62 | 1.74× | 19/20 |
| VectoJS main | 1.759 | 4.065 | 74.42 | 1.80× | 20/20 |
| VectoJS PR 338 | 1.670 | 3.612 | 77.17 | 1.60× | 18/20 |
| Stock Marked | 17.489 | 22.234 | 661.50 | 17.17× | 20/20 |

The six process medians were 1.664×, 1.509×, 1.502×, 1.628×, 1.575×, 1.698×. Of 120 paired rounds, 117 favored this library and 109 cleared 1.20×. The target covers the medians on one input. It cannot guarantee individual writes or other machines.

### Work per stream

The mixed fixture sent 1,442 UTF-16 units to the block lexer in 21 calls, with no direct inline calls. P1 passed 4,401 units in 57 block calls and 1,360 more units in 19 direct inline calls. Within the current block passes, 49 literal and 0 formatted inline jobs completed locally. The two versions both retained 98 of 112 unchanged inline children. These counters omit local scans and allocations. Timing includes them.

The small scanner accepts simple paragraphs, ATX headings, quotes and self-contained inline formatting. It keeps incomplete spans tentative. New definitions can require revisiting earlier inline inputs or the whole source. [Lean models](proofs/README.md) cover partitioning, reuse and conditional equivalence. The TypeScript implementation is checked separately against Marked including all 1,267 prefixes for tokens, links and HTML.

| Input | P1 block units | Current block units | Direct inline units | Rebindings / recoveries | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| late-defs | 20,532 | 9,675 | 4,221 | 2/2 | 1.15× | 1.12× |
| transfer-guide | 27,718 | 6,465 | 10,226 | 10/12 | 1.04× | 3.96× |

### Sensitivity to warmup and chunk size

[Reproduction driver](bench/mixed.mjs) · [Raw paired samples](results/mixed.json)

The first row repeats the original ten-arm procedure in six fresh processes. The remaining rows use four full-token implementations in a single warm process with natural GC. Each sequence has eight warmups and sixteen measured rounds in rotating order. Each batch times four fresh streams, or two above 100 writes. Stream construction and parity checks stay outside timing. Several conditions change together, so the difference cannot be attributed to JIT or GC alone.

Each target size uses six seeded schedules without hints, sampling between half and one-and-a-half times the target UTF-16 units. The last chunk can be shorter. Every implementation is checked against stock Marked at each prefix. Ranges show six run medians.

| Schedule | vs P1 | vs VectoJS PR | vs VectoJS main | Range vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original · ten arms | 1.47× | 1.62× | 1.62× | 1.50–1.70× | 117/120 |
| Original · warm | 2.24× | 2.82× | 2.88× | 2.74–3.22× | 92/96 |
| 8 units · warm | 1.94× | 3.86× | 3.89× | 3.33–4.40× | 96/96 |
| 16 units · warm | 2.02× | 3.56× | 3.69× | 3.23–4.18× | 96/96 |
| 32 units · warm | 2.02× | 3.00× | 3.23× | 2.76–3.46× | 96/96 |
| 64 units · warm | 2.06× | 2.59× | 2.72× | 2.46–3.11× | 92/96 |
| 80 units · warm | 2.10× | 2.58× | 2.71× | 2.43–2.84× | 90/96 |
| 128 units · warm | 1.97× | 2.32× | 2.46× | 2.31–2.59× | 89/96 |
| 256 units · warm | 1.83× | 2.05× | 2.10× | 1.96–2.49× | 92/96 |

### Long lines

[Raw timings](results/tails.json) · [Run before these two additional paths](https://github.com/himself65/marked-incremental/blob/4e1d99d340c2fe7e4b766ce2105101683b75ede9/BENCHMARK.md#mixed-markdown)

After the mixed benchmark, the same warm driver streams a literal ATX heading and a paragraph with one still-open strong delimiter. Each ends with a closer. The six seeded schedules target 32 UTF-16 units per write. The driver checks complete tokens at each prefix, then measures 16 rounds per schedule.

| Input | UTF-16 units | Prefixes | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: |
| heading | 4,230 | 803 | 60.55× | 62.24× |
| unfinished | 4,232 | 803 | 114.69× | 113.28× |

A heading can defer trailing spaces until the next word arrives. A single unmatched marker in an otherwise literal run can stay text while the append contains no potential closer or other markup. The closing write goes back through tokenization. These are favorable cases for repeated appends to one long line. Consumers that read the entire accumulated string at every write also pay to traverse it.

### Different documents

[Independent inputs](bench/replies.mjs) · [Driver](bench/independent.mjs) · [Raw timings](results/independent.json)

Four synthetic replies were written separately from the original fixtures. They became regression tests when we profiled the workshop input. Three seeded schedules at each target chunk size yield 1,070 prefixes. Both implementations passed every full-token comparison. One warm process alternates order, consumes the length of each result and includes natural GC. Six warmups precede 16 timed rounds per schedule with four streams per batch. Each cell gives the median speedup vs VectoJS main and wins out of 48 pairs.

| Reply | 16 units | 80 units | 192 units |
| --- | ---: | ---: | ---: |
| troubleshooting | 2.46× (48/48) | 2.04× (48/48) | 1.91× (48/48) |
| workshop | 1.50× (44/48) | 1.25× (46/48) | 1.24× (43/48) |
| menu | 2.32× (47/48) | 1.85× (47/48) | 1.79× (47/48) |
| journal | 2.53× (48/48) | 1.93× (47/48) | 1.96× (47/48) |

Against P1, 4 of the 15 document medians for tokens were slower. The smallest ratio was 0.758× for fence-long. Against P1, 4 of the 15 document medians for HTML were slower. The smallest ratio was 0.933× for short-paragraphs. See [document-level wins, elapsed times, p95 and heap samples](results/README.md#eligible-comparisons-by-document).

### Isolated processes

[Driver](bench/isolated.mjs) · [Mixed samples](results/isolated.json) · [Local versions](results/isolated-local.json) · [Fence samples](results/isolated-fences.json)

The parent verifies every prefix before timing. A fresh child runs one engine across the entire input set. Six groups cover all six engine permutations, reversing the input order on alternate groups. A round consumes token counts from one original stream or three seeded streams per independent reply. Construction, closing and parity checks stay outside timing. Each child uses 16 warmups and 24 measured rounds per input. Natural GC is included. For each group we divide the control's median time by the candidate's median time. The tables report the median of those six ratios. Scheduling, host load and warmup differ across processes.

The mixed run covers 1,131 prefixes. The local comparison repeats all 1,267 prefixes in the suite, using P1 as the third engine. A value below 1.00× means the current build was slower. The ranges and win counts show how stable each comparison was.

| Input | vs P2 | Range vs P2 | vs VectoJS main | Range vs VectoJS main | Wins vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 0.96× | 0.59–1.21× | 2.45× | 1.82–5.26× | 6/6 |
| troubleshooting-16 | 1.12× | 0.60–2.13× | 2.41× | 1.16–4.44× | 6/6 |
| troubleshooting-80 | 1.19× | 0.60–1.28× | 1.99× | 1.52–2.16× | 6/6 |
| troubleshooting-192 | 1.22× | 1.06–1.48× | 1.86× | 1.61–2.24× | 6/6 |
| workshop-16 | 1.17× | 0.93–1.35× | 1.51× | 1.30–1.92× | 6/6 |
| workshop-80 | 0.99× | 0.73–1.33× | 1.06× | 0.87–1.34× | 4/6 |
| workshop-192 | 1.00× | 0.91–1.30× | 1.29× | 1.12–1.47× | 6/6 |
| menu-16 | 1.03× | 0.86–1.34× | 2.00× | 1.54–2.54× | 6/6 |
| menu-80 | 1.46× | 1.18–1.64× | 1.71× | 1.46–2.16× | 6/6 |
| menu-192 | 1.32× | 1.05–1.60× | 1.73× | 1.46–1.92× | 6/6 |
| journal-16 | 1.14× | 0.96–1.25× | 2.66× | 1.90–3.97× | 6/6 |
| journal-80 | 1.24× | 0.88–1.52× | 1.87× | 1.51–2.67× | 6/6 |
| journal-192 | 1.29× | 0.79–2.66× | 1.68× | 1.62–2.39× | 6/6 |

| Input | vs P2 | Range vs P2 | vs P1 | Range vs P1 | Wins vs P1 |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 0.91× | 0.88–1.01× | 1.96× | 1.49–2.21× | 6/6 |
| table-500 | 1.11× | 0.86–1.47× | 1.20× | 0.97–1.28× | 5/6 |
| table-random-200 | 1.20× | 0.70–1.62× | 1.08× | 0.71–1.55× | 4/6 |
| plain-long | 0.94× | 0.78–1.20× | 1.03× | 0.75–1.21× | 5/6 |
| rich-long | 1.00× | 0.96–1.57× | 4.52× | 3.93–7.06× | 6/6 |
| fence-long | 1.08× | 0.85–1.24× | 1.13× | 0.93–1.21× | 5/6 |
| late-defs | 1.02× | 0.72–1.30× | 1.47× | 0.99–2.05× | 5/6 |
| short-paragraphs | 0.96× | 0.82–1.11× | 0.89× | 0.82–1.02× | 1/6 |
| cue-review | 1.05× | 0.93–1.43× | 1.06× | 0.92–1.12× | 5/6 |
| last-bus | 1.04× | 0.86–1.13× | 1.37× | 0.95–1.51× | 5/6 |
| transfer-guide | 1.03× | 0.77–1.10× | 1.45× | 1.30–1.62× | 6/6 |
| departure-board | 1.95× | 1.50–2.22× | 1.70× | 1.20–2.08× | 6/6 |
| dispatch-log | 1.01× | 0.87–1.11× | 1.26× | 0.90–1.37× | 5/6 |
| display-preview | 1.14× | 0.98–1.48× | 1.35× | 0.91–1.49× | 4/6 |
| inspections | 1.13× | 0.96–1.34× | 1.25× | 1.09–1.35× | 6/6 |

The two isolated comparisons on mixed GFM measured 0.96× and 0.91× against P2. The main comparison with VectoJS therefore gives no evidence of a mixed-input improvement over P2. On `departure-board`, direct calls to Marked inline lexing fell from 560 in P1 to 32, with 1.95× speedup against P2 in the isolated run.

The ordinary `fence-long` case changed direction with the timing procedure. In the full suite the current build took a median 88.73 µs on its first write, 27.11 µs for the sum of 62 middle writes and 70.35 µs on its last write. P1 took 60.42, 37.05 and 57.81 µs respectively. These independent medians exclude loop overhead. The closing write delegates the entire 11,157-unit code block back to Marked. In separate warm processes this input measured 1.13× against P1 and 1.08× against P2 with both ranges spanning 1.00×.

### Code fences and cross-block definitions

The fence run uses the same isolated procedure with seeded boundaries targeting 48 UTF-16 units. `js` emits JavaScript template literals. `docs` encloses ordinary code examples inside a four-backtick fence. `types` has a closed link before a TypeScript fence and repeated index signatures. `refs` completes a reference label that began before a fence. The current build and P2 must agree with stock Marked at every update. A mismatch in the third arm excludes the speedup on that document.

| Input | Writes | Block calls P2 → current | Recoveries P2 → current | vs P2 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: |
| js | 135 | 135 → 2 | 0 → 0 | 15.96× | 11.30× |
| docs | 114 | 114 → 2 | 0 → 0 | 10.96× | 10.75× |
| types | 123 | 122 → 3 | 122 → 3 | 12.37× | 10.04× |
| refs | 52 | 2 → 2 | 1 → 1 | 0.95× | — |

The guard tracks short runs across writes. Reaching the opening width delegates to Marked even in the middle of a line. A bracket before the fence can still force full recovery. On `refs`, VectoJS matched 51 of 52 prefixes. The last write returned a paragraph and code block where the full parser had a definition. A minimal reproduction uses the two chunks `"[a\n\n~~~\nx"` and `"]: /p"`. The mismatch is specific to the pinned control.

Some leads were small. On `late-defs` against Flowdown blocks with Marked, the median was 1.040× and only 7 of 12 pairs favored this build. On `workshop-80` against VectoJS main in isolated processes, the median was 1.060× and 4 of 6 groups favored this build.

These experiments measure selected implementations and output contracts. They exclude UI painting, DOM work, native text layout and mobile bridges. They cannot establish a global speed ranking.

[Marked discussion #4566](https://github.com/markedjs/marked/discussions/4566) · [Browser demo](demo/README.md)
