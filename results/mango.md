# MangoStudio on the same Marked engine

[Method and upstream](../bench/baselines/mango.md) · [Raw samples](mango.json) · [Driver](../bench/mango.mjs)

v26.15.1 · Apple M5 Max · Marked 18.1.2 · 4 warmups · 12 alternating pairs per eligible document and output.

Both implementations receive the same full prefix. MangoStudio uses the benchmark’s version of Marked. Only the adapted token comparison rebuilds links. Payload timing omits links for MangoStudio alone and is excluded from full-output wins.

| Output | Matching prefixes | Eligible documents | Faster medians for marked-incremental |
| --- | ---: | ---: | ---: |
| Complete HTML | 1267/1267 | 15/15 | 15/15 |
| Adapted complete tokens | 1267/1267 | 15/15 | 15/15 |
| Payload only (diagnostic) | 1267/1267 | 15/15 | 15/15 |

## Complete HTML

The first number is marked-incremental and the second is MangoStudio. Ratios are median paired MangoStudio time divided by this library’s time. A dash excludes a document and the last column gives its first differing write, starting at one.

| Input | Wall ms | CPU ms | Write p95 µs | Ratio | Pairs won | First mismatch |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 0.473 / 0.819 | 0.845 / 0.847 | 15.041 / 21.375 | 1.799× | 12/12 | — |
| table-500 | 2.802 / 66.489 | 2.833 / 69.903 | 63.542 / 1744.625 | 23.906× | 12/12 | — |
| table-random-200 | 1.590 / 32.166 | 1.646 / 33.249 | 34.583 / 740.792 | 19.955× | 12/12 | — |
| plain-long | 0.257 / 4.119 | 0.258 / 4.116 | 6.458 / 118.750 | 15.915× | 12/12 | — |
| rich-long | 0.304 / 7.310 | 0.305 / 7.584 | 7.000 / 211.583 | 24.348× | 12/12 | — |
| fence-long | 0.673 / 1.585 | 0.675 / 1.581 | 17.791 / 45.958 | 2.388× | 12/12 | — |
| late-defs | 1.614 / 2.024 | 2.228 / 2.164 | 30.209 / 30.916 | 1.280× | 10/12 | — |
| short-paragraphs | 0.433 / 0.510 | 0.443 / 0.510 | 14.667 / 14.750 | 1.165× | 11/12 | — |
| cue-review | 0.729 / 7.169 | 0.764 / 7.304 | 16.833 / 158.750 | 9.722× | 12/12 | — |
| last-bus | 0.232 / 0.447 | 0.233 / 0.447 | 6.458 / 11.041 | 1.941× | 11/12 | — |
| transfer-guide | 1.277 / 1.352 | 1.302 / 1.356 | 41.875 / 52.583 | 1.051× | 12/12 | — |
| departure-board | 3.183 / 43.397 | 3.496 / 44.484 | 58.125 / 812.542 | 13.627× | 12/12 | — |
| dispatch-log | 0.491 / 0.530 | 0.492 / 0.530 | 14.500 / 14.916 | 1.075× | 11/12 | — |
| display-preview | 0.516 / 0.799 | 0.520 / 0.896 | 18.917 / 27.042 | 1.587× | 12/12 | — |
| inspections | 1.505 / 14.951 | 1.506 / 15.118 | 15.000 / 129.083 | 9.919× | 12/12 | — |

## Adapted complete tokens

The first number is marked-incremental and the second is MangoStudio. Ratios are median paired MangoStudio time divided by this library’s time. A dash excludes a document and the last column gives its first differing write, starting at one.

| Input | Wall ms | CPU ms | Write p95 µs | Ratio | Pairs won | First mismatch |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 0.173 / 0.675 | 0.253 / 0.736 | 6.417 / 18.084 | 3.995× | 12/12 | — |
| table-500 | 0.838 / 55.610 | 0.839 / 57.671 | 17.000 / 1471.583 | 68.385× | 12/12 | — |
| table-random-200 | 0.519 / 26.523 | 0.528 / 27.420 | 8.875 / 606.667 | 53.668× | 12/12 | — |
| plain-long | 0.168 / 4.157 | 0.169 / 4.158 | 4.542 / 120.458 | 24.158× | 12/12 | — |
| rich-long | 0.153 / 7.003 | 0.153 / 6.936 | 3.250 / 201.959 | 45.794× | 12/12 | — |
| fence-long | 0.486 / 0.871 | 0.482 / 0.871 | 14.500 / 25.084 | 1.821× | 12/12 | — |
| late-defs | 1.104 / 1.824 | 1.119 / 1.832 | 19.250 / 26.292 | 1.655× | 12/12 | — |
| short-paragraphs | 0.304 / 0.496 | 0.304 / 0.491 | 10.208 / 14.583 | 1.653× | 12/12 | — |
| cue-review | 0.504 / 6.502 | 0.504 / 6.537 | 11.167 / 144.125 | 13.082× | 12/12 | — |
| last-bus | 0.119 / 0.393 | 0.119 / 0.394 | 3.917 / 10.125 | 3.303× | 12/12 | — |
| transfer-guide | 1.050 / 1.183 | 1.054 / 1.188 | 37.125 / 48.250 | 1.130× | 11/12 | — |
| departure-board | 2.010 / 37.970 | 2.077 / 38.743 | 38.500 / 684.958 | 18.337× | 12/12 | — |
| dispatch-log | 0.374 / 0.489 | 0.369 / 0.489 | 11.375 / 13.250 | 1.329× | 12/12 | — |
| display-preview | 0.484 / 0.535 | 0.484 / 0.536 | 12.208 / 13.375 | 1.040× | 7/12 | — |
| inspections | 1.273 / 15.906 | 1.271 / 16.073 | 14.833 / 141.833 | 12.429× | 12/12 | — |

## Payload only (diagnostic)

The first number is marked-incremental and the second is MangoStudio. Ratios are median paired MangoStudio time divided by this library’s time. A dash excludes a document and the last column gives its first differing write, starting at one.

| Input | Wall ms | CPU ms | Write p95 µs | Ratio | Pairs won | First mismatch |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 0.159 / 0.635 | 0.160 / 0.645 | 5.666 / 17.333 | 3.921× | 12/12 | — |
| table-500 | 0.774 / 55.461 | 0.774 / 57.646 | 16.125 / 1448.792 | 71.539× | 12/12 | — |
| table-random-200 | 0.493 / 26.794 | 0.522 / 27.459 | 9.041 / 606.542 | 53.784× | 12/12 | — |
| plain-long | 0.167 / 4.149 | 0.168 / 4.143 | 4.500 / 120.083 | 24.807× | 12/12 | — |
| rich-long | 0.350 / 7.211 | 0.350 / 7.226 | 10.208 / 209.584 | 20.734× | 12/12 | — |
| fence-long | 0.437 / 0.909 | 0.437 / 0.907 | 13.167 / 27.000 | 1.994× | 12/12 | — |
| late-defs | 1.081 / 1.702 | 1.092 / 1.712 | 19.083 / 24.458 | 1.555× | 12/12 | — |
| short-paragraphs | 0.262 / 0.417 | 0.263 / 0.417 | 8.834 / 11.833 | 1.590× | 12/12 | — |
| cue-review | 0.481 / 6.516 | 0.480 / 6.515 | 10.875 / 145.500 | 13.358× | 12/12 | — |
| last-bus | 0.116 / 0.382 | 0.116 / 0.383 | 4.083 / 9.958 | 3.288× | 12/12 | — |
| transfer-guide | 1.022 / 1.114 | 1.022 / 1.114 | 36.459 / 47.208 | 1.110× | 11/12 | — |
| departure-board | 1.732 / 34.603 | 1.733 / 35.371 | 32.042 / 629.083 | 19.800× | 12/12 | — |
| dispatch-log | 0.381 / 0.491 | 0.382 / 0.492 | 11.791 / 13.875 | 1.251× | 12/12 | — |
| display-preview | 0.415 / 0.607 | 0.416 / 0.607 | 10.167 / 15.625 | 1.464× | 12/12 | — |
| inspections | 0.855 / 15.135 | 0.856 / 15.209 | 9.875 / 132.709 | 17.582× | 12/12 | — |
