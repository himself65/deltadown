# Iris token snapshots

[Adapter and upstream](../bench/baselines/iris.md) · [Driver](../bench/iris.mjs) · [Samples](iris.json)

Node v26.15.1 · Apple M5 Max · Marked 18.1.2 · 4 warmups · 12 measured pairs per eligible document.

Both arms took full source prefixes. The Iris adapter restores omitted whitespace tokens from block offsets. Both use stock Marked 18.1.2. Iris declares ^15.0.12 upstream. This measures adapted token output only.

marked-incremental matched 1267/1267 prefixes. Iris matched 1267/1267 including links and retained snapshots. 15/15 documents qualified for timing. The median paired ratio favored marked-incremental on 15/15.

## Parity and identity

The HTML check renders the tokens with stock Marked outside timing. First differing writes start at one. Reuse columns count identical objects for marked-incremental and Iris, then the number of unchanged values. Rows count only tables whose source changed. Both adjacent snapshots must match Marked.

| Document | Iris exact | Iris HTML | First mismatch | Blocks | Rows |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61/61 | 61/61 | — | 2032 / 1970 / 2032 | 1 / 0 / 1 |
| table-500 | 72/72 | 72/72 | — | 0 / 0 / 0 | 17723 / 17719 / 17723 |
| table-random-200 | 83/83 | 83/83 | — | 83 / 79 / 83 | 8402 / 8201 / 8402 |
| plain-long | 64/64 | 64/64 | — | 0 / 0 / 0 | 0 / 0 / 0 |
| rich-long | 64/64 | 64/64 | — | 0 / 0 / 0 | 0 / 0 / 0 |
| fence-long | 64/64 | 64/64 | — | 63 / 0 / 63 | 0 / 0 / 0 |
| late-defs | 73/73 | 73/73 | — | 2130 / 2002 / 2132 | 0 / 0 / 0 |
| short-paragraphs | 52/52 | 52/52 | — | 2526 / 2475 / 2526 | 0 / 0 / 0 |
| cue-review | 79/79 | 79/79 | — | 0 / 0 / 0 | 0 / 0 / 0 |
| last-bus | 107/107 | 107/107 | — | 201 / 120 / 201 | 0 / 0 / 0 |
| transfer-guide | 94/94 | 94/94 | — | 2263 / 2029 / 2271 | 0 / 0 / 0 |
| departure-board | 103/103 | 103/103 | — | 102 / 101 / 102 | 13270 / 13008 / 13270 |
| dispatch-log | 63/63 | 63/63 | — | 1932 / 1872 / 1932 | 0 / 0 / 0 |
| display-preview | 71/71 | 71/71 | — | 218 / 0 / 218 | 0 / 0 / 0 |
| inspections | 217/217 | 217/217 | — | 1 / 0 / 1 | 0 / 0 / 0 |

## Eligible documents

Each timing column shows marked-incremental first and the Iris adapter second. Wall and process CPU are medians per stream. The p95 pools measured updates. Ratios are the median of paired Iris wall times divided by marked-incremental times. Values below 1× favor Iris. Wins count pairs above 1×.

| Document | Wall ms | CPU ms | Write p95 µs | Ratio | Wins |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 0.229 / 0.781 | 0.251 / 1.016 | 7.542 / 20.709 | 3.500× | 12/12 |
| table-500 | 0.747 / 2.681 | 0.748 / 2.685 | 15.250 / 45.875 | 3.598× | 12/12 |
| table-random-200 | 0.500 / 3.158 | 0.522 / 3.166 | 9.250 / 31.500 | 6.569× | 12/12 |
| plain-long | 0.182 / 4.256 | 0.186 / 4.368 | 4.708 / 123.584 | 23.689× | 12/12 |
| rich-long | 0.144 / 7.931 | 0.145 / 8.097 | 3.291 / 232.459 | 54.428× | 12/12 |
| fence-long | 0.148 / 0.730 | 0.148 / 0.731 | 4.083 / 20.625 | 4.946× | 12/12 |
| late-defs | 1.098 / 2.363 | 1.202 / 3.404 | 18.542 / 35.000 | 2.172× | 12/12 |
| short-paragraphs | 0.131 / 0.531 | 0.133 / 0.547 | 3.791 / 13.666 | 4.153× | 12/12 |
| cue-review | 0.442 / 8.217 | 0.441 / 8.390 | 13.542 / 183.041 | 18.900× | 12/12 |
| last-bus | 0.147 / 0.707 | 0.149 / 0.707 | 5.875 / 14.167 | 4.811× | 12/12 |
| transfer-guide | 1.088 / 1.797 | 1.160 / 2.976 | 46.792 / 67.333 | 1.663× | 12/12 |
| departure-board | 0.681 / 4.226 | 0.679 / 4.228 | 11.416 / 54.084 | 6.510× | 12/12 |
| dispatch-log | 0.136 / 0.838 | 0.137 / 0.835 | 3.750 / 22.167 | 6.159× | 12/12 |
| display-preview | 0.522 / 0.783 | 0.575 / 0.784 | 18.083 / 17.958 | 1.854× | 12/12 |
| inspections | 1.317 / 15.963 | 1.314 / 16.193 | 14.041 / 137.708 | 12.197× | 12/12 |
