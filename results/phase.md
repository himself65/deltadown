# P5 compared with P4 and VectoJS

Each fresh child process measures one implementation. Each of the six execution orders includes 16 warmups and 24 measured streams per input and implementation. For each order, divide the control median by the P5 median. The reported speedup is the median of these six ratios. Values above 1× favor P5. A dash excludes the control for that input if any token or link differs from stock Marked.

v26.15.1 · Apple M5 Max · Marked 18.1.2 · 2101 synthetic prefixes. The controls are [P4](https://github.com/himself65/marked-incremental/tree/e79c5aef8f17817ed46330ab0682bb7a0cafa434) and [VectoJS main](../bench/baselines/vecto-hawk.md). The 15 suite inputs keep their original chunks. The additional cases target 48 UTF-16 units with seed 1978823. The two alternate splits repeat the same source with seed 1978824.

[Driver](../bench/isolated.mjs) · [Samples](isolated-phase.json) · [Method and limits](../BENCHMARK.md#isolated-processes)

| Input | Writes | Block calls P4 → P5 | vs P4 | Groups won | vs VectoJS | Groups won |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 8 → 8 | 1.060× | 5/6 | 4.040× | 6/6 |
| table-500 | 72 | 1 → 1 | 0.926× | 2/6 | 142.978× | 6/6 |
| table-random-200 | 83 | 3 → 3 | 0.971× | 3/6 | 82.242× | 6/6 |
| plain-long | 64 | 0 → 0 | 1.048× | 3/6 | 167.425× | 6/6 |
| rich-long | 64 | 0 → 0 | 1.001× | 3/6 | 128.095× | 6/6 |
| fence-long | 64 | 0 → 0 | 1.015× | 3/6 | 46.243× | 6/6 |
| late-defs | 73 | 69 → 69 | 1.116× | 5/6 | 1.564× | 5/6 |
| short-paragraphs | 52 | 0 → 0 | 1.061× | 4/6 | 4.530× | 6/6 |
| cue-review | 79 | 0 → 0 | 1.283× | 5/6 | 30.388× | 6/6 |
| last-bus | 107 | 31 → 31 | 1.029× | 4/6 | 2.145× | 5/6 |
| transfer-guide | 94 | 94 → 94 | 1.228× | 5/6 | 6.955× | 6/6 |
| departure-board | 103 | 2 → 2 | 1.165× | 5/6 | 94.393× | 6/6 |
| dispatch-log | 63 | 0 → 0 | 1.206× | 5/6 | 5.720× | 6/6 |
| display-preview | 71 | 2 → 2 | 1.081× | 3/6 | 5.847× | 6/6 |
| inspections | 217 | 95 → 95 | 1.275× | 6/6 | 24.063× | 6/6 |
| js | 135 | 0 → 0 | 1.130× | 5/6 | 26.445× | 6/6 |
| docs | 114 | 0 → 0 | 1.220× | 5/6 | 26.295× | 6/6 |
| types | 123 | 3 → 3 | 1.275× | 6/6 | 12.821× | 6/6 |
| refs | 52 | 2 → 2 | 1.267× | 6/6 | — | — |
| js-alt | 133 | 0 → 0 | 1.147× | 4/6 | 31.643× | 6/6 |
| docs-alt | 111 | 0 → 0 | 1.238× | 5/6 | 20.855× | 6/6 |
| checklist | 44 | 16 → 16 | 1.335× | 5/6 | 18.205× | 6/6 |
| loose | 46 | 46 → 16 | 21.778× | 6/6 | 18.186× | 6/6 |
| nested | 76 | 76 → 81 | 6.907× | 6/6 | 7.793× | 6/6 |

## Task item reuse

Each sample contains 80 tasks. The tight list uses single newlines, the loose list uses blank lines, and each nested item has a formatted child. Count equal items at the same index in consecutive Marked snapshots, then check whether the implementation reused that object. This counts opportunities across writes. Whole-source calls are a subset of block calls. A local scan or array copy still costs time.

| Input | P5 full calls | Equal items | Reused by P5 | Reused by P4 | Reused by VectoJS |
| --- | ---: | ---: | ---: | ---: | ---: |
| checklist | 1 | 1679 | 1663 | 1663 | 0 |
| loose | 1 | 1772 | 1756 | 0 | 0 |
| nested | 9 | 2913 | 2662 | 0 | 0 |

## Mismatches that exclude an input

- VectoJS on `refs` at write 52

Rebuild with `npm run bench:isolated`. Recheck the saved samples and regenerate this report with `npm run bench:phase` after setting up the same controls.
