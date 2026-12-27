# Streaming with different output contracts

[Engines and configuration](../bench/baselines/grammars/README.md) · [Samples](grammars.json) · [Driver](../bench/grammars.mjs)

v26.15.1 · Apple M5 Max · 1267 synthetic updates per pass.

Complete tokens and complete HTML are separate runs of marked-incremental. Every update matched fresh Marked 18.1.2, including links and retained token snapshots. Incremark produces an AST. streaming-markdown emits events consumed by counters. MD4C rebuilds HTML from the source on each update. It differed from Marked on 1112/1267 updates. Differences in grammar, output format and how much work is deferred until close prevent a common ranking.

The same deltas go to each implementation. After six warmups, twelve measured rounds rotate starting order and direction. Timers include appending, consuming output sizes or events and finalization. They exclude stream construction, module and Wasm loading, validation, sanitization and the DOM. Raw samples include per-write nanoseconds. Stream totals and close use medians. Write p95 is the pooled nearest rank, excluding close.

## Wall time per stream (ms)

| Input | Updates | Complete tokens | Complete HTML | Incremark micromark | Incremark default | streaming-markdown events | MD4C HTML |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 0.181 | 0.471 | 8.773 | 1.167 | 0.378 | 1.082 |
| table-500 | 72 | 0.951 | 2.738 | 1656.417 | 119.344 | 4.078 | 22.078 |
| table-random-200 | 83 | 0.500 | 1.126 | 516.169 | 42.494 | 2.020 | 8.529 |
| plain-long | 64 | 0.049 | 0.280 | 73.566 | 5.047 | 0.485 | 0.501 |
| rich-long | 64 | 0.085 | 0.268 | 72.051 | 9.566 | 0.280 | 0.771 |
| fence-long | 64 | 0.020 | 0.336 | 19.348 | 2.015 | 0.152 | 0.810 |
| late-defs | 73 | 1.073 | 1.432 | 11.362 | 1.939 | 0.447 | 1.399 |
| short-paragraphs | 52 | 0.051 | 0.213 | 4.782 | 0.606 | 0.329 | 0.470 |
| cue-review | 79 | 0.261 | 0.614 | 68.870 | 9.156 | 0.280 | 0.875 |
| last-bus | 107 | 0.171 | 0.297 | 6.413 | 1.036 | 0.051 | 0.207 |
| transfer-guide | 94 | 0.948 | 1.211 | 6.892 | 0.774 | 0.208 | 1.272 |
| departure-board | 103 | 0.730 | 1.658 | 766.976 | 59.275 | 1.918 | 9.938 |
| dispatch-log | 63 | 0.059 | 0.269 | 5.451 | 0.654 | 0.396 | 0.569 |
| display-preview | 71 | 0.066 | 0.327 | 13.246 | 1.640 | 0.510 | 0.758 |
| inspections | 217 | 0.747 | 1.243 | 163.444 | 24.468 | 0.269 | 1.484 |

## Process CPU per stream (ms)

| Input | Updates | Complete tokens | Complete HTML | Incremark micromark | Incremark default | streaming-markdown events | MD4C HTML |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 0.195 | 0.532 | 9.514 | 1.263 | 0.388 | 1.171 |
| table-500 | 72 | 1.135 | 4.644 | 2612.847 | 154.404 | 7.197 | 29.304 |
| table-random-200 | 83 | 0.540 | 1.611 | 693.315 | 51.014 | 3.772 | 8.870 |
| plain-long | 64 | 0.050 | 0.280 | 74.473 | 4.990 | 0.483 | 0.504 |
| rich-long | 64 | 0.092 | 0.276 | 77.334 | 9.768 | 0.281 | 0.772 |
| fence-long | 64 | 0.020 | 0.337 | 19.682 | 2.016 | 0.152 | 0.810 |
| late-defs | 73 | 1.076 | 1.540 | 15.331 | 2.308 | 0.469 | 1.535 |
| short-paragraphs | 52 | 0.052 | 0.219 | 5.021 | 0.627 | 0.330 | 0.471 |
| cue-review | 79 | 0.263 | 0.617 | 71.429 | 9.287 | 0.281 | 0.872 |
| last-bus | 107 | 0.205 | 0.337 | 7.872 | 1.083 | 0.052 | 0.209 |
| transfer-guide | 94 | 0.957 | 1.328 | 7.517 | 0.778 | 0.208 | 1.269 |
| departure-board | 103 | 0.802 | 1.979 | 1048.090 | 67.893 | 3.782 | 10.650 |
| dispatch-log | 63 | 0.059 | 0.274 | 5.855 | 0.661 | 0.401 | 0.567 |
| display-preview | 71 | 0.067 | 0.336 | 14.093 | 1.667 | 0.516 | 0.764 |
| inspections | 217 | 0.770 | 1.382 | 171.476 | 25.012 | 0.270 | 1.511 |

## Write p95 (µs)

| Input | Updates | Complete tokens | Complete HTML | Incremark micromark | Incremark default | streaming-markdown events | MD4C HTML |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 11.125 | 17.375 | 238.167 | 35.583 | 8.458 | 30.791 |
| table-500 | 72 | 31.167 | 98.416 | 50097.792 | 3683.000 | 115.042 | 670.584 |
| table-random-200 | 83 | 11.125 | 25.250 | 12630.416 | 1024.583 | 45.209 | 194.041 |
| plain-long | 64 | 0.833 | 7.375 | 2305.459 | 140.291 | 8.958 | 14.167 |
| rich-long | 64 | 1.833 | 4.958 | 2042.041 | 266.083 | 5.000 | 20.584 |
| fence-long | 64 | 0.375 | 7.042 | 543.375 | 54.125 | 2.708 | 22.459 |
| late-defs | 73 | 23.042 | 26.709 | 259.000 | 46.291 | 11.083 | 35.708 |
| short-paragraphs | 52 | 1.209 | 5.958 | 101.458 | 16.375 | 6.542 | 16.083 |
| cue-review | 79 | 11.375 | 18.208 | 1610.667 | 204.125 | 11.708 | 19.542 |
| last-bus | 107 | 6.709 | 8.542 | 118.000 | 22.916 | 1.083 | 3.084 |
| transfer-guide | 94 | 44.250 | 47.375 | 125.875 | 15.375 | 5.833 | 27.375 |
| departure-board | 103 | 16.708 | 28.750 | 15786.709 | 1110.750 | 55.500 | 180.167 |
| dispatch-log | 63 | 2.334 | 7.375 | 148.167 | 23.500 | 17.375 | 16.459 |
| display-preview | 71 | 1.375 | 7.167 | 385.041 | 40.875 | 24.667 | 18.500 |
| inspections | 217 | 9.750 | 13.250 | 1432.708 | 206.084 | 3.042 | 12.000 |

## Close (µs)

| Input | Updates | Complete tokens | Complete HTML | Incremark micromark | Incremark default | streaming-markdown events | MD4C HTML |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 0.625 | 0.521 | 55.501 | 7.292 | 1.146 | 0.374 |
| table-500 | 72 | 0.458 | 0.646 | 45221.605 | 3183.104 | 1.500 | 1.166 |
| table-random-200 | 83 | 0.375 | 0.354 | 59.187 | 19.291 | 1.000 | 0.708 |
| plain-long | 64 | 0.333 | 0.355 | 2253.979 | 139.584 | 1.208 | 0.355 |
| rich-long | 64 | 0.334 | 0.313 | 2106.708 | 307.292 | 0.876 | 0.417 |
| fence-long | 64 | 0.312 | 0.334 | 47.562 | 11.479 | 0.729 | 0.291 |
| late-defs | 73 | 0.312 | 0.229 | 46.271 | 8.854 | 0.521 | 0.188 |
| short-paragraphs | 52 | 0.167 | 0.125 | 2.125 | 1.416 | 0.646 | 0.146 |
| cue-review | 79 | 0.375 | 0.479 | 1615.751 | 219.792 | 1.020 | 0.438 |
| last-bus | 107 | 0.334 | 0.291 | 50.604 | 10.062 | 0.812 | 0.208 |
| transfer-guide | 94 | 0.354 | 0.438 | 44.500 | 7.396 | 0.562 | 0.229 |
| departure-board | 103 | 0.438 | 0.500 | 69.604 | 21.709 | 0.980 | 0.854 |
| dispatch-log | 63 | 0.333 | 0.230 | 47.751 | 5.937 | 0.688 | 0.292 |
| display-preview | 71 | 0.333 | 0.188 | 48.854 | 9.459 | 0.438 | 0.229 |
| inspections | 217 | 0.416 | 0.479 | 1434.855 | 212.188 | 0.833 | 0.395 |
