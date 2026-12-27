# P6 compared with P5 and VectoJS

Each fresh child process measures one implementation. Each of the six execution orders includes 16 warmups and 24 measured streams per input and implementation. For each order, divide the control median by the P6 median. The reported speedup is the median of these six ratios. Values above 1× favor P6. A dash excludes the control for that input if any token or link differs from stock Marked.

v26.15.1 · Apple M5 Max · Marked 18.1.2 · 2101 synthetic prefixes. The controls are [P5](https://github.com/himself65/marked-incremental/tree/58f0f299f8e957d53a297ae57c6c82f4e2f422f2) and [VectoJS main](../bench/baselines/vecto-hawk.md). The 15 suite inputs keep their original chunks. The additional cases target 48 UTF-16 units with seed 1978823. The two alternate splits repeat the same source with seed 1978824.

[Driver](../bench/isolated.mjs) · [Samples](isolated-phase.json) · [Method and limits](../BENCHMARK.md#isolated-processes)

| Input | Writes | Block calls P5 → P6 | vs P5 | Groups won | vs VectoJS | Groups won |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 8 → 8 | 1.018× | 4/6 | 3.958× | 6/6 |
| table-500 | 72 | 1 → 1 | 1.089× | 4/6 | 165.019× | 6/6 |
| table-random-200 | 83 | 3 → 3 | 1.262× | 6/6 | 134.615× | 6/6 |
| plain-long | 64 | 0 → 0 | 1.010× | 4/6 | 164.430× | 6/6 |
| rich-long | 64 | 0 → 0 | 1.030× | 4/6 | 120.118× | 6/6 |
| fence-long | 64 | 0 → 0 | 1.017× | 3/6 | 46.029× | 6/6 |
| late-defs | 73 | 69 → 69 | 1.032× | 4/6 | 1.673× | 6/6 |
| short-paragraphs | 52 | 0 → 0 | 0.975× | 3/6 | 4.324× | 6/6 |
| cue-review | 79 | 0 → 0 | 1.008× | 4/6 | 29.991× | 6/6 |
| last-bus | 107 | 31 → 31 | 1.011× | 3/6 | 2.239× | 6/6 |
| transfer-guide | 94 | 94 → 94 | 0.993× | 2/6 | 6.825× | 6/6 |
| departure-board | 103 | 2 → 2 | 1.011× | 4/6 | 99.066× | 6/6 |
| dispatch-log | 63 | 0 → 0 | 0.791× | 1/6 | 3.979× | 6/6 |
| display-preview | 71 | 2 → 2 | 0.971× | 1/6 | 6.150× | 6/6 |
| inspections | 217 | 95 → 95 | 0.971× | 2/6 | 24.883× | 6/6 |
| js | 135 | 0 → 0 | 1.042× | 4/6 | 24.749× | 6/6 |
| docs | 114 | 0 → 0 | 1.047× | 5/6 | 22.557× | 6/6 |
| types | 123 | 3 → 2 | 1.029× | 4/6 | 11.033× | 6/6 |
| refs | 52 | 2 → 2 | 1.015× | 3/6 | — | — |
| js-alt | 133 | 0 → 0 | 1.070× | 6/6 | 24.117× | 6/6 |
| docs-alt | 111 | 0 → 0 | 1.060× | 5/6 | 17.922× | 6/6 |
| checklist | 44 | 16 → 16 | 1.010× | 4/6 | 15.684× | 6/6 |
| loose | 46 | 16 → 16 | 0.910× | 2/6 | 17.283× | 6/6 |
| nested | 76 | 81 → 81 | 1.011× | 4/6 | 8.724× | 6/6 |

## Task item reuse

Each sample contains 80 tasks. The tight list uses single newlines, the loose list uses blank lines, and each nested item has a formatted child. Count equal items at the same index in consecutive Marked snapshots, then check whether the implementation reused that object. This counts opportunities across writes. Whole-source calls are a subset of block calls. A local scan or array copy still costs time.

| Input | P6 full calls | Equal items | Reused by P6 | Reused by P5 | Reused by VectoJS |
| --- | ---: | ---: | ---: | ---: | ---: |
| checklist | 1 | 1679 | 1663 | 1663 | 0 |
| loose | 1 | 1772 | 1756 | 1756 | 0 |
| nested | 9 | 2913 | 2662 | 2662 | 0 |

## Mismatches that exclude an input

- VectoJS on `refs` at write 52

Rebuild with `npm run bench:isolated`. Recheck the saved samples and regenerate this report with `npm run bench:phase` after setting up the same controls.
