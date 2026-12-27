# Reproducing the lexer comparison

[Measured results and raw data](results/README.md) · [Original inputs](fixtures/cases.ts) · [Additional inputs](fixtures/holdout.ts) · [Drivers](bench/arms.mjs)

## Run from a fresh checkout

Use a full Git checkout so setup can read P1 at `bc84fdf`, P2 at `7b89759` and P3 at `722d287`. Use Node 26.15.1 for the recorded environment. The adapters use Node's built-in TypeScript support. The reference and common-engine controls use the locked Marked 18.1.2 dependency. The separate Flowdown native HTML comparison runs its own engine. No registry installation of this prototype is necessary.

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

The benchmark setup downloads fixed upstream snapshots and license files into ignored directories. Source digests are verified before the adapters run. The benchmark scripts do not ship in the library package. Recompute only the report with `npm run bench:report`. To try a shorter smoke run set `ROUNDS=1` before running `npm run bench:all`. The full benchmark replaces the local results for all cases. The memory, token, phase and HTML reporting scripts verify the library and fixture fingerprints. Rebuild the library after source edits. The separate `bench:mixed` command always runs at full length and writes both `results/mixed.json` and `results/tails.json`.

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

[Eligibility and results](results/cross-project.md) · [HaarNess and related work](bench/baselines/projection.md) · [Duya and Keryx](bench/baselines/extra.md) · [Flowdown](bench/baselines/flowdown.md) · [Lovia, OpenTUI and Svelte](bench/baselines/field.md)

`bench:snapshots` builds the library and runs the field, extra, Flowdown and HaarNess drivers in four separate processes. The [same timer](bench/snapshot.mjs) alternates pairs for 12 measured rounds after four warmups. Both implementations get the full source prefix, including for token updates. A document qualifies only if every result matches stock Marked. Duya retains its terminal sanitizer but omits its CJK plugin. Keryx receives the stock renderer. Flowdown's native parser and its block splitter with Marked are separate controls. HaarNess runs with a shared block cache and with a fresh cache per stream. See the linked method notes before comparing them.

## Procedure

1. Generate eight synthetic field-note documents and seven rail scenarios. The first six rail scenarios use different seeds and content, including CRLF, multilingual text, nested markup and references. All were used during validation. The seventh, `inspections`, was added specifically to measure a long nested list after profiling the short reply. All implementations get exactly the same strings in the same order. Uniform and deterministic weighted chunks can cut through lines, cells and escapes. No boundary hints go to the lexer.
2. Run the audit separately. Compare every result with a fresh full lex of that exact prefix, using Node's deep strict equality. Check array elements and the link dictionary independently. Check the final output after the optional close operation. For equal blocks, rows and inline spans in changing paragraphs at the same position in consecutive reference outputs, measure how often each implementation returns the same object. One row may count many times.
3. During the audit only, count calls to the shared `Lexer.prototype.lex` receiving the entire raw or normalized prefix. This includes the first update and a growing single block. Count UTF-16 input units, including repeated headers, direct inline calls for suffixes and cells, and probes to the stock GFM table rule. The synthetic five-unit recognition header counts each time. The stock lexer may do internal work beyond its measured input. Both literal and simple formatted writes can construct tokens without calling Marked. Local scans and allocations still take time. The probe cannot see the separate CLI module or calls to lower-level block tokenization. Work counts do not measure elapsed time.
4. Time the writes on the same Node process. Each case has two warmups for each arm followed by two complete rotations of ten positions, with reversed order in the second cycle. Each arm starts with a fresh stream and a forced GC outside timing. Cache-clearing, asynchronous factory setup and imports are outside timing. A check of the output length consumes each snapshot. No token serialization, deep comparisons, parser, DOM or UI work is included. Strings can remain lazy in V8, which especially benefits the single literal path.
5. Record wall time, process CPU and individual write latency. Process CPU includes concurrent runtime work such as garbage collection. Use the median of paired baseline/candidate wall ratios and report the pooled nearest-rank write p95. Time any close operation separately. Tiny timings are sensitive to overhead and host load. The machine was shared, and load varied substantially.
6. Measure heap separately in one fresh child process per case and arm. Sample V8 heap after each write, then force GC while keeping the final snapshot and stream alive. Report deltas from the empty stream after GC. A single cold sample includes initialization, can miss within-write allocations, and does not estimate total RSS or sustained memory use.
7. In a separate process compare stock `new Marked()`, the previous extension and the current extension. Every prefix must yield the exact stock HTML. Time synchronous `parse(sourceSoFar)` and the UTF-8 byte length of the result, with three warmups and 12 measured rounds, alternating direction every three rounds. Inputs are prepared in advance. Natural GC is included. This measures the full-source hook and HTML creation, independently of any DOM, React or other rendering work.

## Mixed Markdown

[P4 vs P3](results/phase.md) · [Earlier P2 report](https://github.com/himself65/marked-incremental/blob/7b89759a93111d5c22c916bbcf26a1d8435ccc26/BENCHMARK.md#mixed-markdown) · [All 15 documents](results/README.md) · [Full-source comparisons](results/cross-project.md)

We pinned [P1 at bc84fdf](https://github.com/himself65/marked-incremental/tree/bc84fdff0a9c0bed57b880753447e4c622f13448), P2 at 7b89759, P3 at 722d287 and [VectoJS main at 571430d](bench/baselines/vecto-hawk.md). P1 is the previous version in the ten-arm benchmark. The isolated process tests compare P2 and P3 directly with this build. This is a shared machine. Timings from separate runs have different load and warmup histories.

**Target.** The median paired ratio of VectoJS main time to our time must exceed 1.20 on the original 61 updates in the full suite and separately in each of six fresh processes. Each process keeps the same two warmups, ten implementations, forced GC, per-write timers and 20 measured rounds. Run `npm run bench:target` on the recorded results after building. The check compares unrounded medians and verifies that the bundle and input fingerprints agree. A ratio of 1.20 means 16.7% less elapsed time.

| Full tokens | Median ms per stream | CPU ms | Write p95 µs | Speedup | Wins |
| --- | ---: | ---: | ---: | ---: | ---: |
| Current | 0.666 | 2.092 | 47.83 | — | — |
| P1 | 1.344 | 2.806 | 58.79 | 2.08× | 17/20 |
| VectoJS main | 1.409 | 3.269 | 61.13 | 2.02× | 19/20 |
| VectoJS PR 338 | 1.468 | 2.734 | 61.12 | 2.02× | 19/20 |
| Stock Marked | 13.737 | 18.770 | 475.17 | 20.40× | 20/20 |

The six process medians were 2.101×, 2.124×, 2.082×, 2.078×, 1.991×, 2.109×. Of 120 paired rounds, 118 favored this library and 118 cleared 1.20×. The target covers the medians on one input. It cannot guarantee individual writes or other machines.

### Work per stream

The mixed fixture sent 552 UTF-16 units to Marked in 8 block calls, with no direct inline calls. P1 sent 4,401 units in 57 block calls and 1,360 more in 19 direct inline calls. Within the current block passes, 32 literal and 0 formatted inline jobs completed locally. The current build retained 98 of 112 unchanged inline children. These counters omit local scans and allocations. Timing includes them.

The small scanner accepts simple paragraphs, ATX headings, quotes, tight checkbox lists, code fences and self-contained inline formatting. It keeps incomplete spans tentative. New definitions can require revisiting earlier inline inputs or the whole source. [Lean models](proofs/README.md) cover partitioning, reuse and conditional equivalence. The TypeScript implementation is checked separately against Marked including all 1,267 prefixes for tokens, links and HTML.

| Input | P1 block units | Current block units | Direct inline units | Rebindings / recoveries | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| late-defs | 20,532 | 9,675 | 4,221 | 2/2 | 1.11× | 1.23× |
| transfer-guide | 27,718 | 6,465 | 10,226 | 10/12 | 1.11× | 3.77× |

### Sensitivity to warmup and chunk size

[Reproduction driver](bench/mixed.mjs) · [Raw paired samples](results/mixed.json)

The first row repeats the original ten-arm procedure in six fresh processes. The remaining rows use four full-token implementations in a single warm process with natural GC. Each sequence has eight warmups and sixteen measured rounds in rotating order. Each batch times four fresh streams, or two above 100 writes. Stream construction and parity checks stay outside timing. Several conditions change together, so the difference cannot be attributed to JIT or GC alone.

Each target size uses six seeded schedules without hints, sampling between half and one-and-a-half times the target UTF-16 units. The last chunk can be shorter. Every implementation is checked against stock Marked at each prefix. Ranges show six run medians.

| Schedule | vs P1 | vs VectoJS PR | vs VectoJS main | Range vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original · ten arms | 1.92× | 2.06× | 2.08× | 1.99–2.12× | 118/120 |
| Original · warm | 3.03× | 3.83× | 3.99× | 3.04–4.56× | 96/96 |
| 8 units · warm | 2.28× | 4.24× | 4.29× | 3.89–4.83× | 96/96 |
| 16 units · warm | 2.33× | 3.85× | 3.93× | 3.48–4.70× | 96/96 |
| 32 units · warm | 2.17× | 3.15× | 3.38× | 2.77–3.97× | 96/96 |
| 64 units · warm | 2.56× | 3.42× | 3.33× | 2.91–4.07× | 96/96 |
| 80 units · warm | 2.33× | 3.00× | 3.12× | 2.61–3.43× | 95/96 |
| 128 units · warm | 2.66× | 3.08× | 3.37× | 2.71–4.15× | 93/96 |
| 256 units · warm | 2.44× | 2.62× | 2.76× | 2.21–3.05× | 94/96 |

### Long lines

[Raw timings](results/tails.json) · [Run before these two additional paths](https://github.com/himself65/marked-incremental/blob/4e1d99d340c2fe7e4b766ce2105101683b75ede9/BENCHMARK.md#mixed-markdown)

After the mixed benchmark, the same warm driver streams a literal ATX heading and a paragraph with one still-open strong delimiter. Each ends with a closer. The six seeded schedules target 32 UTF-16 units per write. The driver checks complete tokens at each prefix, then measures 16 rounds per schedule.

| Input | UTF-16 units | Prefixes | vs P1 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: |
| heading | 4,230 | 803 | 59.98× | 62.79× |
| unfinished | 4,232 | 803 | 112.64× | 110.70× |

A heading can defer trailing spaces until the next word arrives. A single unmatched marker in an otherwise literal run can stay text while the append contains no potential closer or other markup. The closing write goes back through tokenization. These are favorable cases for repeated appends to one long line. Consumers that read the entire accumulated string at every write also pay to traverse it.

### Different documents

[Independent inputs](bench/replies.mjs) · [Driver](bench/independent.mjs) · [Raw timings](results/independent.json)

Four synthetic replies were written separately from the original fixtures. They became regression tests when we profiled the workshop input. Three seeded schedules at each target chunk size yield 1,070 prefixes. Both implementations passed every full-token comparison. One warm process alternates order, consumes the length of each result and includes natural GC. Six warmups precede 16 timed rounds per schedule with four streams per batch. Each cell gives the median speedup vs VectoJS main and wins out of 48 pairs.

| Reply | 16 units | 80 units | 192 units |
| --- | ---: | ---: | ---: |
| troubleshooting | 2.44× (48/48) | 2.06× (44/48) | 1.96× (47/48) |
| workshop | 1.40× (47/48) | 1.25× (42/48) | 1.23× (42/48) |
| menu | 2.15× (48/48) | 1.84× (47/48) | 1.71× (44/48) |
| journal | 2.38× (48/48) | 1.87× (45/48) | 1.92× (48/48) |

Against P1, 5 of the 15 document medians for tokens were slower. The smallest ratio was 0.844× for inspections. Against P1, 2 of the 15 document medians for HTML were slower. The smallest ratio was 0.969× for short-paragraphs. See [document-level wins, elapsed times, p95 and heap samples](results/README.md#eligible-comparisons-by-document).

### Isolated processes

[Driver](bench/isolated.mjs) · [Mixed samples](results/isolated.json) · [Local versions](results/isolated-local.json) · [Fence samples](results/isolated-fences.json)

The parent verifies every prefix before timing. A fresh child runs one engine across the entire input set. Six groups cover all six engine permutations, reversing the input order on alternate groups. A round consumes token counts from one original stream or three seeded streams per independent reply. Construction, closing and parity checks stay outside timing. Each child uses 16 warmups and 24 measured rounds per input. Natural GC is included. For each group we divide the control's median time by the candidate's median time. The tables report the median of those six ratios. Scheduling, host load and warmup differ across processes.

The mixed run covers 1,131 prefixes. The local comparison repeats all 1,267 prefixes in the suite, using P1 as the third engine. A value below 1.00× means the current build was slower. The ranges and win counts show how stable each comparison was.

| Input | vs P2 | Range vs P2 | vs VectoJS main | Range vs VectoJS main | Wins vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 0.99× | 0.76–1.06× | 2.20× | 1.86–3.06× | 6/6 |
| troubleshooting-16 | 1.15× | 0.81–1.31× | 2.02× | 1.55–2.45× | 6/6 |
| troubleshooting-80 | 1.19× | 0.71–1.26× | 2.14× | 1.21–2.97× | 6/6 |
| troubleshooting-192 | 1.18× | 0.86–1.36× | 1.72× | 1.64–2.65× | 6/6 |
| workshop-16 | 0.99× | 0.62–1.12× | 1.57× | 0.97–1.88× | 5/6 |
| workshop-80 | 0.74× | 0.63–1.29× | 0.86× | 0.66–1.27× | 2/6 |
| workshop-192 | 0.96× | 0.78–1.15× | 1.23× | 1.00–1.45× | 6/6 |
| menu-16 | 1.25× | 0.79–1.71× | 2.15× | 1.46–3.20× | 6/6 |
| menu-80 | 1.39× | 1.04–1.75× | 1.83× | 1.18–2.17× | 6/6 |
| menu-192 | 1.23× | 0.85–1.36× | 1.60× | 0.87–2.16× | 5/6 |
| journal-16 | 0.96× | 0.68–1.51× | 2.11× | 1.63–2.62× | 6/6 |
| journal-80 | 0.87× | 0.44–1.00× | 1.74× | 0.94–2.08× | 5/6 |
| journal-192 | 1.05× | 0.85–1.17× | 1.68× | 0.95–2.91× | 5/6 |

| Input | vs P2 | Range vs P2 | vs P1 | Range vs P1 | Wins vs P1 |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 1.39× | 1.13–1.48× | 2.60× | 2.18–3.66× | 6/6 |
| table-500 | 1.03× | 0.87–1.27× | 1.11× | 0.88–1.32× | 4/6 |
| table-random-200 | 1.21× | 1.07–1.26× | 1.17× | 1.09–1.28× | 6/6 |
| plain-long | 1.01× | 0.91–1.27× | 1.01× | 0.94–1.50× | 4/6 |
| rich-long | 0.97× | 0.80–1.08× | 5.10× | 4.29–6.25× | 6/6 |
| fence-long | 2.77× | 2.02–4.98× | 2.61× | 1.99–3.49× | 6/6 |
| late-defs | 1.13× | 0.90–1.25× | 1.53× | 1.27–2.39× | 6/6 |
| short-paragraphs | 0.95× | 0.77–1.24× | 0.95× | 0.81–1.22× | 3/6 |
| cue-review | 1.01× | 0.72–1.33× | 1.00× | 0.78–1.23× | 2/6 |
| last-bus | 1.04× | 0.81–1.23× | 1.30× | 1.11–1.44× | 6/6 |
| transfer-guide | 0.95× | 0.75–1.08× | 1.45× | 1.15–1.63× | 6/6 |
| departure-board | 1.82× | 1.65–1.88× | 1.73× | 1.29–1.95× | 6/6 |
| dispatch-log | 1.05× | 0.84–1.26× | 1.15× | 0.79–1.28× | 5/6 |
| display-preview | 1.26× | 0.95–1.48× | 1.39× | 1.15–2.02× | 6/6 |
| inspections | 1.39× | 1.02–1.51× | 1.29× | 1.00–1.51× | 6/6 |

The independent Chinese repair guide (`workshop-80`) reversed direction. Its median vs VectoJS was 1.248× in alternating pairs and 0.862× in isolated processes, where only two of six groups favored P4. The three schedules sent 548, 465 and 379 units to the block lexer, unchanged from P2. The new fence and task paths cannot explain a reduction on this input. The two mixed-input comparisons with P2 also differed (0.987× and 1.386×). Report each timing procedure separately.

### Changes since P3

[All 24 isolated comparisons, individual wins and list reuse](results/phase.md) · [Raw samples](results/isolated-phase.json) · [P3](https://github.com/himself65/marked-incremental/tree/722d2873200977c380f9601277b58724ae8341fa)

The [P4 source](https://github.com/himself65/marked-incremental/commit/ab6acb99c3a0c3fa344c9cf8b50e8115cd9722e0) was built with the same bundler as P3. The phase run uses the same six orders, the 15 suite inputs, four fence examples, two alternate splits and three task lists. P4 and P3 matched all 2,101 full prefixes. The VectoJS snapshot had one mismatch on the last write of `refs`, excluding that document. In this run P4 had lower medians on 19/24 inputs vs P3 and 22/23 eligible inputs vs VectoJS. Inputs with two schedules count twice. The earlier P2 comparisons used separate processes.

| Input | P3 → P4 block calls | P3 → P4 units | vs P3 | Range vs P3 | vs VectoJS |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 21 → 8 | 1,442 → 552 | 1.43× | 0.97–3.50× | 3.15× |
| fence-long | 2 → 0 | 11,349 → 0 | 2.56× | 2.00–3.44× | 45.78× |
| js | 2 → 0 | 6,416 → 0 | 1.68× | 1.26–2.06× | 23.46× |
| docs | 2 → 0 | 5,454 → 0 | 1.34× | 1.21–1.93× | 19.66× |
| types | 3 → 3 | 11,782 → 11,782 | 1.03× | 0.89–1.16× | 10.49× |
| refs | 2 → 2 | 2,465 → 2,465 | 1.05× | 0.93–1.16× | — |
| checklist | 44 → 16 | 44,155 → 555 | 12.78× | 10.30–18.22× | 15.58× |
| loose | 46 → 46 | 48,305 → 48,305 | 1.00× | 0.88–1.67× | 0.99× |
| nested | 76 → 76 | 135,653 → 135,653 | 0.99× | 0.82–1.91× | 1.55× |

A simple, unindented opening line can now produce a code token locally. An exact closing line after a short, interrupted run can reuse the earlier body when the closer is followed by exactly two LFs and a non-whitespace character. A partial marker that can still complete across the boundary or a possible reference definition delegates. In particular the closing write of `types` still requires recovery.

Tight checkbox lists keep a cursor before the provisional item. When a sibling arrives in pieces, the scanner can send just the previous item and the unfinished line to Marked. The 80-item checklist retained 1,663 of 1,679 equal items by reference across 44 writes. It still needed 16 block calls, one on the whole source. Loose and nested lists keep the original general parsing path and did not retain individual items in this experiment. Even with zero block calls, the scanner and snapshot allocations take time.

The loose list measured 0.988× vs VectoJS with three wins in six groups. Relative to P3, the weakest case was `last-bus` at 0.909×. Both inputs still used the same number of block calls as P3. The separate ten-arm suite has five token medians below P1, including `inspections` at 0.844×. The different warmups and competing workloads do not support attributing all regressions to a particular code change.

Hawk's `transfer-guide` median (1.684 ms vs 2.938 ms) was faster in the ten-arm run, with matching token payloads on only 30 of 94 writes and no full snapshots with matching metadata. This result is reported outside the equivalence ranking.

### Code fences and cross-block definitions

The fence run uses the same isolated procedure with seeded boundaries targeting 48 UTF-16 units. `js` emits JavaScript template literals. `docs` encloses ordinary code examples inside a four-backtick fence. `types` has a closed link before a TypeScript fence and repeated index signatures. `refs` completes a reference label that began before a fence. The current build and P2 must agree with stock Marked at every update. A mismatch in the third arm excludes the speedup on that document.

| Input | Writes | Block calls P2 → current | Recoveries P2 → current | vs P2 | vs VectoJS main |
| --- | ---: | ---: | ---: | ---: | ---: |
| js | 135 | 135 → 0 | 0 → 0 | 20.81× | 18.48× |
| docs | 114 | 114 → 0 | 0 → 0 | 16.04× | 17.34× |
| types | 123 | 122 → 3 | 122 → 3 | 11.47× | 9.71× |
| refs | 52 | 2 → 2 | 1 → 1 | 0.94× | — |

The guard tracks short runs across writes. A full run outside the exact close path delegates to Marked even in the middle of a line. A bracket before the fence can still force full recovery. On `refs`, VectoJS matched 51 of 52 prefixes. The last write returned a paragraph and code block where the full parser had a definition. A minimal reproduction uses the two chunks `"[a\n\n~~~\nx"` and `"]: /p"`. The mismatch is specific to the pinned control.

These experiments measure selected implementations and output contracts. They exclude UI painting, DOM work, native text layout and mobile bridges. They cannot establish a global speed ranking.

[Marked discussion #4566](https://github.com/markedjs/marked/discussions/4566) · [Browser demo](demo/README.md)
