# Incremental Marked benchmark

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 18 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

| Input | Bytes | Writes | Incremental | Full | Vecto PR | Vecto main | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.989 | 11.154 | 1.015 | 1.142 | 11.48× | 1.07× | 1.12× | 15/18 |
| table-500 | 29034 | 72 | 3.706 | 89.486 | 91.544 | 93.469 | 23.12× | 24.34× | 24.21× | 18/18 |
| table-random-200 | 12149 | 83 | 2.928 | 48.710 | 51.000 | 48.090 | 18.57× | 17.67× | 17.75× | 18/18 |
| plain-long | 11896 | 64 | 0.102 | 7.430 | 7.466 | 7.335 | 71.01× | 76.62× | 73.91× | 18/18 |
| rich-long | 5675 | 64 | 19.879 | 17.739 | 19.103 | 23.525 | 0.95× | 1.04× | 1.28× | 15/18 |
| fence-long | 11212 | 64 | 0.147 | 1.150 | 1.192 | 1.811 | 7.82× | 7.46× | 12.58× | 18/18 |
| late-defs | 5430 | 73 | 6.298 | 44.057 | 4.703 | 5.158 | 7.63× | 0.80× | 0.71× | 6/18 |
| short-paragraphs | 6943 | 52 | 0.733 | 8.103 | 0.475 | 0.584 | 11.40× | 0.80× | 0.91× | 6/18 |

## Prefix agreement and reuse

Full checks include the array metadata. Payload compares only array elements. Links compares the link dictionary. End compares the final payload after an explicit close where available. Raw split checks use a fresh splitter as their own reference.

| Arm | Full checks | Payload | Links | End payload | Full inputs | Lexer units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 533/533 | 533/533 | 533/533 | 8/8 | 533 | 3076281 |
| incremental | 533/533 | 533/533 | 533/533 | 8/8 | 73 | 295040 |
| vecto | 533/533 | 533/533 | 533/533 | 8/8 | 207 | 2553506 |
| vecto-main | 533/533 | 533/533 | 533/533 | 8/8 | 207 | 2553506 |
| hawk | 0/533 | 531/533 | 0/533 | 8/8 | 353 | 2585694 |
| qwen-cli | 0/533 | 532/533 | 0/533 | 7/8 | — | — |
| qwen-stock | 2/533 | 533/533 | 2/533 | 8/8 | 207 | 2551999 |
| split-marked | 533/533 | 533/533 | 533/533 | 8/8 | 202 | 2551977 |
| split | — | 533/533 raw | — | — | — | — |

For incremental, the numerator is the number of identical object references on consecutive writes. The denominator counts deeply equal reference blocks or rows at the same position. Spaces are excluded. Full inputs count Marked calls that received the whole current source, including initial reads. Conservative fallback is a subset of those writes.

| Input | Blocks | Rows | Full inputs | Fallback | Table updates | Literal updates | Lexer units | Full units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 2032/2032 | 223/223 | 1 | 0 | 2 | 0 | 7683 | 151622 |
| table-500 | — | 17723/17723 | 1 | 0 | 71 | 0 | 36708 | 1059714 |
| table-random-200 | 83/83 | 8602/8602 | 1 | 0 | 80 | 0 | 21129 | 537594 |
| plain-long | — | — | 1 | 0 | 0 | 63 | 185 | 386592 |
| rich-long | — | — | 64 | 0 | 0 | 0 | 184406 | 184406 |
| fence-long | 63/63 | — | 1 | 0 | 0 | 62 | 11368 | 364360 |
| late-defs | 2074/2132 | — | 3 | 2 | 0 | 0 | 24803 | 208029 |
| short-paragraphs | 2526/2526 | — | 1 | 0 | 0 | 0 | 8758 | 183964 |

## Per-case results

Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.

### mixed-gfm

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 11.154 | 13.383 | 363.54 | 0.001 | 5.51 | 1.31 | 0/2032 | 0/223 | 61 |
| incremental | 0.989 | 2.506 | 34.58 | 0.001 | 2.15 | 1.12 | 2032/2032 | 223/223 | 1 |
| vecto | 1.015 | 2.563 | 39.79 | 0.001 | 2.22 | 0.99 | 2024/2032 | 222/223 | 1 |
| vecto-main | 1.142 | 2.575 | 44.75 | 0.001 | 2.18 | 1.01 | 2024/2032 | 222/223 | 1 |
| hawk | 1.672 | 2.961 | 51.83 | 0.576 | 3.02 | 1.11 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 1.768 | 3.303 | 58.75 | 0.000 | 2.23 | 1.18 | 2030/2032 | 222/223 | — |
| qwen-stock | 1.243 | 2.431 | 36.88 | 0.000 | 2.10 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 2.630 | 4.112 | 77.04 | 0.000 | 3.07 | 1.07 | 2031/2032 | 222/223 | 0 |
| split | 1.431 | 2.688 | 37.92 | 0.000 | 1.70 | 0.74 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 89.486 | 99.791 | 2726.71 | 0.001 | 16.50 | 2.00 | — | 0/17723 | 72 |
| incremental | 3.706 | 12.620 | 108.17 | 0.001 | 4.90 | 2.01 | — | 17723/17723 | 1 |
| vecto | 91.544 | 98.601 | 2578.38 | 0.001 | 16.58 | 2.02 | — | 0/17723 | 72 |
| vecto-main | 93.469 | 102.499 | 2683.83 | 0.002 | 16.22 | 2.02 | — | 0/17723 | 72 |
| hawk | 96.273 | 103.900 | 2729.96 | 4.399 | 16.49 | 2.01 | — | 0/17723 | 72 |
| qwen-cli | 147.573 | 193.495 | 5756.96 | 0.001 | 60.40 | 47.47 | — | 0/17723 | — |
| qwen-stock | 98.440 | 105.050 | 2787.04 | 0.001 | 16.58 | 2.01 | — | 0/17723 | 72 |
| split-marked | 118.566 | 123.531 | 3457.42 | 0.001 | 17.06 | 2.05 | — | 0/17723 | 72 |
| split | 27.626 | 35.477 | 768.83 | 0.000 | 4.62 | 0.50 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 48.710 | 55.621 | 1266.75 | 0.001 | 9.39 | 1.45 | 0/83 | 0/8602 | 83 |
| incremental | 2.928 | 8.027 | 75.83 | 0.001 | 4.19 | 1.37 | 83/83 | 8602/8602 | 1 |
| vecto | 51.000 | 55.884 | 1271.54 | 0.001 | 9.47 | 1.49 | 83/83 | 200/8602 | 1 |
| vecto-main | 48.090 | 54.069 | 1290.17 | 0.001 | 9.37 | 1.47 | 83/83 | 200/8602 | 1 |
| hawk | 51.154 | 55.200 | 1286.46 | 1.989 | 9.19 | 1.48 | 0/83 | 0/8602 | 83 |
| qwen-cli | 78.948 | 92.205 | 2448.33 | 0.000 | 32.64 | 23.20 | 83/83 | 200/8602 | — |
| qwen-stock | 51.836 | 55.942 | 1344.58 | 0.001 | 9.27 | 1.56 | 83/83 | 200/8602 | 1 |
| split-marked | 66.605 | 71.857 | 1624.83 | 0.000 | 9.43 | 1.54 | 83/83 | 200/8602 | 0 |
| split | 16.100 | 21.987 | 365.79 | 0.000 | 4.92 | 0.71 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 7.430 | 12.523 | 213.25 | 0.001 | 1.44 | 0.61 | — | — | 64 |
| incremental | 0.102 | 0.124 | 1.08 | 0.001 | 0.60 | 0.34 | — | — | 1 |
| vecto | 7.466 | 12.851 | 220.46 | 0.002 | 1.48 | 0.65 | — | — | 64 |
| vecto-main | 7.335 | 12.569 | 216.50 | 0.001 | 1.60 | 0.74 | — | — | 64 |
| hawk | 7.152 | 12.476 | 207.08 | 0.317 | 1.37 | 0.53 | — | — | 64 |
| qwen-cli | 1.914 | 7.142 | 57.38 | 0.000 | 0.49 | 0.01 | — | — | — |
| qwen-stock | 8.391 | 13.486 | 243.21 | 0.001 | 1.30 | 0.44 | — | — | 64 |
| split-marked | 11.827 | 16.968 | 349.12 | 0.000 | 2.11 | 0.77 | — | — | 64 |
| split | 4.662 | 9.601 | 136.79 | 0.000 | 1.83 | 0.64 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 17.739 | 17.305 | 946.25 | 0.001 | 5.01 | 0.94 | — | — | 64 |
| incremental | 19.879 | 17.921 | 798.67 | 0.001 | 5.19 | 0.93 | — | — | 64 |
| vecto | 19.103 | 17.320 | 782.29 | 0.002 | 5.18 | 0.97 | — | — | 64 |
| vecto-main | 23.525 | 18.261 | 1124.83 | 0.002 | 5.21 | 0.96 | — | — | 64 |
| hawk | 17.371 | 16.992 | 939.08 | 0.609 | 5.19 | 0.94 | — | — | 64 |
| qwen-cli | 19.212 | 20.468 | 1261.92 | 0.000 | 6.22 | 3.33 | — | — | — |
| qwen-stock | 24.667 | 17.341 | 799.12 | 0.001 | 4.97 | 0.96 | — | — | 64 |
| split-marked | 22.256 | 19.963 | 1170.08 | 0.001 | 5.20 | 0.96 | — | — | 64 |
| split | 2.824 | 5.824 | 109.42 | 0.000 | 1.37 | 0.56 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.150 | 1.493 | 41.13 | 0.000 | 1.03 | 0.44 | 0/63 | — | 64 |
| incremental | 0.147 | 0.171 | 1.92 | 0.001 | 0.56 | 0.41 | 63/63 | — | 1 |
| vecto | 1.192 | 1.635 | 51.25 | 0.001 | 0.97 | 0.42 | 63/63 | — | 1 |
| vecto-main | 1.811 | 1.629 | 67.25 | 0.001 | 0.98 | 0.43 | 63/63 | — | 1 |
| hawk | 1.540 | 1.921 | 47.42 | 0.135 | 1.05 | 0.45 | 0/63 | — | 64 |
| qwen-cli | 4.828 | 6.749 | 201.67 | 0.000 | 1.03 | 0.75 | 63/63 | — | — |
| qwen-stock | 2.930 | 4.659 | 102.62 | 0.000 | 0.93 | 0.39 | 63/63 | — | 1 |
| split-marked | 6.409 | 7.421 | 290.67 | 0.000 | 2.03 | 0.68 | 63/63 | — | 0 |
| split | 4.798 | 6.526 | 150.04 | 0.000 | 0.83 | -0.12 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 44.057 | 39.025 | 1970.54 | 0.001 | 5.51 | 1.19 | 0/2132 | — | 73 |
| incremental | 6.298 | 8.272 | 261.67 | 0.001 | 5.96 | 1.18 | 2074/2132 | — | 3 |
| vecto | 4.703 | 6.658 | 131.46 | 0.001 | 4.39 | 1.13 | 2067/2132 | — | 3 |
| vecto-main | 5.158 | 6.739 | 209.04 | 0.001 | 4.53 | 1.14 | 2067/2132 | — | 3 |
| hawk | 6.145 | 6.825 | 245.21 | 1.686 | 4.83 | 1.21 | 1989/2132 | — | 2 |
| qwen-cli | 6.436 | 8.232 | 359.46 | 0.000 | 5.15 | 1.83 | 2072/2132 | — | — |
| qwen-stock | 5.996 | 8.181 | 271.25 | 0.001 | 4.40 | 1.16 | 2072/2132 | — | 3 |
| split-marked | 12.516 | 16.812 | 716.42 | 0.001 | 5.34 | 1.25 | 2072/2132 | — | 2 |
| split | 6.279 | 9.470 | 441.50 | 0.000 | 4.18 | 0.88 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 8.103 | 10.836 | 422.33 | 0.001 | 4.62 | 0.85 | 0/2526 | — | 52 |
| incremental | 0.733 | 1.470 | 45.21 | 0.001 | 1.83 | 0.98 | 2526/2526 | — | 1 |
| vecto | 0.475 | 1.095 | 18.29 | 0.001 | 1.70 | 0.78 | 2526/2526 | — | 1 |
| vecto-main | 0.584 | 1.208 | 39.00 | 0.001 | 1.58 | 0.79 | 2526/2526 | — | 1 |
| hawk | 0.959 | 1.921 | 55.54 | 0.418 | 1.79 | 0.96 | 2425/2526 | — | 2 |
| qwen-cli | 1.819 | 4.081 | 103.00 | 0.000 | 1.54 | 0.86 | 2526/2526 | — | — |
| qwen-stock | 1.280 | 2.685 | 57.75 | 0.000 | 1.83 | 0.94 | 2526/2526 | — | 1 |
| split-marked | 2.946 | 5.421 | 136.58 | 0.000 | 2.57 | 0.87 | 2526/2526 | — | 0 |
| split | 1.751 | 4.232 | 61.46 | 0.000 | 1.46 | 0.64 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
