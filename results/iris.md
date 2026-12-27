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
| mixed-gfm | 0.233 / 0.804 | 0.287 / 1.231 | 7.750 / 22.000 | 3.802× | 12/12 |
| table-500 | 0.784 / 2.681 | 0.882 / 2.718 | 15.792 / 45.875 | 3.462× | 12/12 |
| table-random-200 | 0.460 / 2.947 | 0.462 / 3.016 | 8.250 / 29.917 | 6.433× | 12/12 |
| plain-long | 0.287 / 5.313 | 0.282 / 5.072 | 12.000 / 168.667 | 18.433× | 12/12 |
| rich-long | 0.186 / 9.503 | 0.197 / 9.295 | 5.166 / 285.292 | 50.331× | 12/12 |
| fence-long | 0.173 / 0.859 | 0.174 / 0.886 | 5.000 / 25.083 | 4.895× | 12/12 |
| late-defs | 1.335 / 2.547 | 2.669 / 4.511 | 32.875 / 55.750 | 1.927× | 12/12 |
| short-paragraphs | 0.130 / 0.548 | 0.133 / 0.551 | 3.625 / 15.000 | 4.272× | 12/12 |
| cue-review | 0.389 / 7.598 | 0.416 / 7.700 | 12.208 / 169.667 | 19.429× | 12/12 |
| last-bus | 0.216 / 0.632 | 0.217 / 0.633 | 10.416 / 12.792 | 2.932× | 11/12 |
| transfer-guide | 1.072 / 1.742 | 1.166 / 2.700 | 44.083 / 66.458 | 1.647× | 12/12 |
| departure-board | 0.761 / 4.544 | 0.792 / 5.162 | 13.167 / 58.250 | 6.105× | 12/12 |
| dispatch-log | 0.148 / 0.858 | 0.149 / 0.859 | 4.041 / 23.084 | 5.783× | 12/12 |
| display-preview | 0.724 / 0.862 | 0.746 / 0.884 | 19.459 / 20.959 | 1.365× | 11/12 |
| inspections | 1.198 / 16.326 | 1.196 / 16.595 | 13.042 / 137.916 | 13.619× | 12/12 |
