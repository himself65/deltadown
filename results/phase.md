# P7 compared with P6 and VectoJS

Each fresh child process measures one implementation. Each of the six execution orders includes 16 warmups and 24 measured streams per input and implementation. For each order, divide the control median by the P7 median. The reported speedup is the median of these six ratios. Values above 1× favor P7. A dash excludes the control for that input if any token or link differs from stock Marked.

v26.15.1 · Apple M5 Max · Marked 18.1.2 · 2101 synthetic prefixes. The controls are [P6](https://github.com/himself65/marked-incremental/tree/33aed7c96eb19a724b24493b14f76c40082588ee) and [VectoJS main](../bench/baselines/vecto-hawk.md). The 15 suite inputs keep their original chunks. The additional cases target 48 UTF-16 units with seed 1978823. The two alternate splits repeat the same source with seed 1978824.

[Driver](../bench/isolated.mjs) · [Samples](isolated-phase.json) · [Method and limits](../BENCHMARK.md#isolated-processes)

| Input | Writes | Block calls P6 → P7 | vs P6 | Groups won | vs VectoJS | Groups won |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 8 → 8 | 0.960× | 2/6 | 3.911× | 6/6 |
| table-500 | 72 | 1 → 1 | 1.028× | 6/6 | 174.534× | 6/6 |
| table-random-200 | 83 | 3 → 3 | 1.020× | 4/6 | 131.094× | 6/6 |
| plain-long | 64 | 0 → 0 | 1.014× | 4/6 | 175.439× | 6/6 |
| rich-long | 64 | 0 → 0 | 1.046× | 3/6 | 121.390× | 6/6 |
| fence-long | 64 | 0 → 0 | 1.002× | 3/6 | 54.384× | 6/6 |
| late-defs | 73 | 69 → 69 | 0.925× | 2/6 | 1.843× | 6/6 |
| short-paragraphs | 52 | 0 → 0 | 0.869× | 2/6 | 4.767× | 6/6 |
| cue-review | 79 | 0 → 0 | 0.934× | 2/6 | 31.187× | 6/6 |
| last-bus | 107 | 31 → 23 | 1.746× | 6/6 | 4.175× | 6/6 |
| transfer-guide | 94 | 94 → 94 | 0.943× | 2/6 | 6.886× | 6/6 |
| departure-board | 103 | 2 → 2 | 0.926× | 2/6 | 101.608× | 6/6 |
| dispatch-log | 63 | 0 → 0 | 1.264× | 5/6 | 5.919× | 6/6 |
| display-preview | 71 | 2 → 2 | 1.016× | 3/6 | 6.721× | 6/6 |
| inspections | 217 | 95 → 95 | 1.064× | 4/6 | 24.085× | 6/6 |
| js | 135 | 0 → 0 | 1.017× | 4/6 | 23.847× | 6/6 |
| docs | 114 | 0 → 0 | 0.997× | 3/6 | 21.907× | 6/6 |
| types | 123 | 2 → 0 | 0.855× | 0/6 | 10.085× | 6/6 |
| refs | 52 | 2 → 2 | 0.708× | 0/6 | — | — |
| js-alt | 133 | 0 → 0 | 1.020× | 4/6 | 22.597× | 6/6 |
| docs-alt | 111 | 0 → 0 | 1.019× | 4/6 | 18.951× | 6/6 |
| checklist | 44 | 16 → 16 | 1.150× | 4/6 | 15.738× | 6/6 |
| loose | 46 | 16 → 16 | 1.038× | 5/6 | 17.134× | 6/6 |
| nested | 76 | 81 → 81 | 0.994× | 2/6 | 8.827× | 6/6 |

## Task item reuse

Each sample contains 80 tasks. The tight list uses single newlines, the loose list uses blank lines, and each nested item has a formatted child. Count equal items at the same index in consecutive Marked snapshots, then check whether the implementation reused that object. This counts opportunities across writes. Whole-source calls are a subset of block calls. A local scan or array copy still costs time.

| Input | P7 full calls | Equal items | Reused by P7 | Reused by P6 | Reused by VectoJS |
| --- | ---: | ---: | ---: | ---: | ---: |
| checklist | 1 | 1679 | 1663 | 1663 | 0 |
| loose | 1 | 1772 | 1756 | 1756 | 0 |
| nested | 9 | 2913 | 2662 | 2662 | 0 |

## Mismatches that exclude an input

- VectoJS on `refs` at write 52

Rebuild with `npm run bench:isolated`. Recheck the saved samples and regenerate this report with `npm run bench:phase` after setting up the same controls.
