# P4 compared with P3 and VectoJS

Each fresh child measures a single implementation. All six orders run, each with 16 warmups and 24 measured streams per document. For each group, divide the control median by the current median. The reported speedup is the median of these six ratios. Above 1× favors P4. A dash excludes a control with any token or link mismatch.

v26.15.1 · Apple M5 Max · Marked 18.1.2 · 2101 synthetic prefixes. The controls are [P3](https://github.com/himself65/marked-incremental/tree/722d2873200977c380f9601277b58724ae8341fa) and [VectoJS main](../bench/baselines/vecto-hawk.md). The 15 suite inputs keep their original chunks. The additional cases target 48 UTF-16 units with seed 1978823. The two alternate splits repeat the same source with seed 1978824.

[Driver](../bench/isolated.mjs) · [Samples](isolated-phase.json) · [Method and limits](../BENCHMARK.md#isolated-processes)

| Input | Writes | Block calls P3 → P4 | vs P3 | Groups won | vs VectoJS | Groups won |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 21 → 8 | 1.428× | 5/6 | 3.146× | 6/6 |
| table-500 | 72 | 1 → 1 | 1.005× | 3/6 | 122.684× | 6/6 |
| table-random-200 | 83 | 3 → 3 | 1.063× | 3/6 | 100.775× | 6/6 |
| plain-long | 64 | 0 → 0 | 1.048× | 5/6 | 159.273× | 6/6 |
| rich-long | 64 | 0 → 0 | 1.129× | 5/6 | 113.745× | 6/6 |
| fence-long | 64 | 2 → 0 | 2.564× | 6/6 | 45.783× | 6/6 |
| late-defs | 73 | 69 → 69 | 0.997× | 3/6 | 1.453× | 6/6 |
| short-paragraphs | 52 | 0 → 0 | 1.044× | 4/6 | 4.156× | 6/6 |
| cue-review | 79 | 0 → 0 | 1.046× | 3/6 | 26.410× | 6/6 |
| last-bus | 107 | 31 → 31 | 0.909× | 2/6 | 2.157× | 6/6 |
| transfer-guide | 94 | 94 → 94 | 1.118× | 4/6 | 6.099× | 6/6 |
| departure-board | 103 | 2 → 2 | 0.972× | 3/6 | 76.392× | 6/6 |
| dispatch-log | 63 | 0 → 0 | 0.980× | 3/6 | 4.435× | 6/6 |
| display-preview | 71 | 3 → 2 | 1.311× | 5/6 | 4.938× | 6/6 |
| inspections | 217 | 95 → 95 | 1.197× | 5/6 | 26.114× | 6/6 |
| js | 135 | 2 → 0 | 1.683× | 6/6 | 23.458× | 6/6 |
| docs | 114 | 2 → 0 | 1.342× | 6/6 | 19.660× | 6/6 |
| types | 123 | 3 → 3 | 1.027× | 3/6 | 10.495× | 6/6 |
| refs | 52 | 2 → 2 | 1.054× | 5/6 | — | — |
| js-alt | 133 | 2 → 0 | 1.517× | 6/6 | 20.251× | 6/6 |
| docs-alt | 111 | 2 → 0 | 1.409× | 6/6 | 16.940× | 6/6 |
| checklist | 44 | 44 → 16 | 12.780× | 6/6 | 15.575× | 6/6 |
| loose | 46 | 46 → 46 | 1.001× | 3/6 | 0.988× | 3/6 |
| nested | 76 | 76 → 76 | 0.991× | 3/6 | 1.550× | 6/6 |

## Task item reuse

Each sample contains 80 tasks. The tight list uses single newlines, the loose list uses blank lines, and each nested item has a formatted child. Count equal items at the same index in consecutive Marked snapshots, then check whether the implementation reused that object. This counts opportunities across writes. Whole-source calls are a subset of block calls. A local scan or array copy still costs time.

| Input | P4 full calls | Equal items | Reused by P4 | Reused by P3 | Reused by VectoJS |
| --- | ---: | ---: | ---: | ---: | ---: |
| checklist | 1 | 1679 | 1663 | 0 | 0 |
| loose | 46 | 1772 | 0 | 0 | 0 |
| nested | 76 | 2913 | 0 | 0 | 0 |

## Excluded updates

- VectoJS on refs, writes 52

Rebuild with `npm run bench:isolated`. Recheck the saved samples and regenerate this report with `npm run bench:phase` after setting up the same controls.
