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
| mixed-gfm | 0.443 / 0.839 | 0.697 / 0.964 | 13.667 / 21.291 | 1.867× | 11/12 | — |
| table-500 | 2.844 / 65.818 | 2.927 / 68.844 | 63.042 / 1715.291 | 23.351× | 12/12 | — |
| table-random-200 | 1.735 / 35.488 | 1.812 / 36.773 | 33.250 / 850.375 | 20.577× | 12/12 | — |
| plain-long | 0.242 / 4.270 | 0.243 / 4.263 | 6.083 / 121.750 | 17.189× | 12/12 | — |
| rich-long | 0.280 / 7.460 | 0.280 / 7.572 | 6.625 / 218.083 | 26.287× | 12/12 | — |
| fence-long | 0.794 / 1.723 | 0.821 / 1.715 | 25.334 / 52.625 | 2.264× | 12/12 | — |
| late-defs | 1.708 / 2.093 | 1.909 / 2.338 | 34.958 / 39.417 | 1.250× | 12/12 | — |
| short-paragraphs | 0.521 / 0.602 | 0.522 / 0.615 | 17.333 / 18.459 | 1.170× | 12/12 | — |
| cue-review | 0.761 / 7.356 | 0.781 / 7.584 | 16.584 / 161.584 | 9.617× | 12/12 | — |
| last-bus | 0.393 / 0.623 | 0.421 / 0.628 | 14.417 / 15.334 | 1.587× | 12/12 | — |
| transfer-guide | 1.418 / 1.460 | 1.418 / 1.466 | 46.666 / 56.667 | 1.032× | 9/12 | — |
| departure-board | 3.745 / 44.823 | 4.274 / 45.859 | 63.458 / 828.750 | 12.159× | 12/12 | — |
| dispatch-log | 0.459 / 0.555 | 0.470 / 0.556 | 13.417 / 15.834 | 1.213× | 12/12 | — |
| display-preview | 0.708 / 0.810 | 0.728 / 0.813 | 17.709 / 23.833 | 1.134× | 12/12 | — |
| inspections | 1.478 / 15.527 | 1.479 / 15.774 | 13.625 / 133.625 | 10.441× | 12/12 | — |

## Adapted complete tokens

The first number is marked-incremental and the second is MangoStudio. Ratios are median paired MangoStudio time divided by this library’s time. A dash excludes a document and the last column gives its first differing write, starting at one.

| Input | Wall ms | CPU ms | Write p95 µs | Ratio | Pairs won | First mismatch |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 0.162 / 0.743 | 0.174 / 0.798 | 6.292 / 20.375 | 4.292× | 12/12 | — |
| table-500 | 0.928 / 62.411 | 0.941 / 65.409 | 23.083 / 1678.708 | 69.052× | 12/12 | — |
| table-random-200 | 0.569 / 29.965 | 0.587 / 30.913 | 10.333 / 682.292 | 53.017× | 12/12 | — |
| plain-long | 0.174 / 4.195 | 0.174 / 4.232 | 4.500 / 122.625 | 23.699× | 12/12 | — |
| rich-long | 0.151 / 6.789 | 0.151 / 6.995 | 5.500 / 206.584 | 46.035× | 12/12 | — |
| fence-long | 0.530 / 0.914 | 0.530 / 0.913 | 17.833 / 28.000 | 1.681× | 12/12 | — |
| late-defs | 1.261 / 1.914 | 1.296 / 1.942 | 23.042 / 29.458 | 1.513× | 12/12 | — |
| short-paragraphs | 0.378 / 0.492 | 0.378 / 0.492 | 12.667 / 14.417 | 1.295× | 11/12 | — |
| cue-review | 0.534 / 6.644 | 0.534 / 6.649 | 12.667 / 147.708 | 12.341× | 12/12 | — |
| last-bus | 0.234 / 0.468 | 0.528 / 0.917 | 10.458 / 11.667 | 2.047× | 11/12 | — |
| transfer-guide | 1.101 / 1.238 | 1.111 / 1.288 | 40.833 / 51.458 | 1.107× | 11/12 | — |
| departure-board | 1.814 / 35.087 | 1.821 / 35.868 | 33.292 / 678.959 | 20.375× | 12/12 | — |
| dispatch-log | 0.349 / 0.528 | 0.350 / 0.528 | 10.916 / 14.667 | 1.507× | 12/12 | — |
| display-preview | 0.365 / 0.577 | 0.365 / 0.577 | 9.625 / 14.250 | 1.574× | 12/12 | — |
| inspections | 1.012 / 14.325 | 1.004 / 14.367 | 10.375 / 124.291 | 14.041× | 12/12 | — |

## Payload only (diagnostic)

The first number is marked-incremental and the second is MangoStudio. Ratios are median paired MangoStudio time divided by this library’s time. A dash excludes a document and the last column gives its first differing write, starting at one.

| Input | Wall ms | CPU ms | Write p95 µs | Ratio | Pairs won | First mismatch |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 0.175 / 0.646 | 0.177 / 0.740 | 6.583 / 19.583 | 3.817× | 12/12 | — |
| table-500 | 0.791 / 55.828 | 0.792 / 58.064 | 16.000 / 1455.459 | 70.440× | 12/12 | — |
| table-random-200 | 0.523 / 28.655 | 0.546 / 29.410 | 9.417 / 645.584 | 55.244× | 12/12 | — |
| plain-long | 0.171 / 4.292 | 0.171 / 4.288 | 4.458 / 125.791 | 25.053× | 12/12 | — |
| rich-long | 0.306 / 7.518 | 0.307 / 8.069 | 9.959 / 261.541 | 31.501× | 12/12 | — |
| fence-long | 0.538 / 0.887 | 0.536 / 0.886 | 16.333 / 29.000 | 1.699× | 12/12 | — |
| late-defs | 1.232 / 1.725 | 1.251 / 1.746 | 26.500 / 25.916 | 1.413× | 11/12 | — |
| short-paragraphs | 0.293 / 0.427 | 0.293 / 0.427 | 10.250 / 12.334 | 1.450× | 12/12 | — |
| cue-review | 0.541 / 6.637 | 0.542 / 6.754 | 12.792 / 147.250 | 12.464× | 12/12 | — |
| last-bus | 0.211 / 0.405 | 0.212 / 0.406 | 9.833 / 10.458 | 1.917× | 12/12 | — |
| transfer-guide | 1.108 / 1.159 | 1.109 / 1.159 | 40.417 / 48.916 | 1.041× | 10/12 | — |
| departure-board | 1.927 / 36.413 | 1.952 / 37.155 | 36.292 / 662.166 | 18.765× | 12/12 | — |
| dispatch-log | 0.407 / 0.572 | 0.399 / 0.560 | 14.125 / 17.209 | 1.422× | 11/12 | — |
| display-preview | 0.456 / 0.720 | 0.456 / 0.722 | 14.541 / 18.250 | 1.568× | 12/12 | — |
| inspections | 1.118 / 15.276 | 1.119 / 15.306 | 11.250 / 131.708 | 13.524× | 12/12 | — |
