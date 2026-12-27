# Incremental Marked benchmark

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 20 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

[Mixed Markdown and chunk-size analysis](../BENCHMARK.md#mixed-markdown)

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the pre-optimization build](https://github.com/himself65/marked-incremental/commit/bc84fdff0a9c0bed57b880753447e4c622f13448). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

### Original workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.389 | 0.575 | 7.615 | 0.601 | 0.637 | 1.51× | 19.39× | 1.56× | 1.70× | 20/20 |
| table-500 | 29034 | 72 | 1.410 | 1.411 | 90.457 | 90.129 | 89.312 | 1.01× | 63.15× | 65.65× | 64.91× | 20/20 |
| table-random-200 | 12149 | 83 | 0.961 | 0.975 | 40.459 | 39.256 | 39.060 | 0.97× | 42.13× | 41.17× | 41.87× | 20/20 |
| plain-long | 11896 | 64 | 0.079 | 0.103 | 5.872 | 6.089 | 6.251 | 1.36× | 77.06× | 78.03× | 78.59× | 20/20 |
| rich-long | 5675 | 64 | 0.186 | 0.756 | 13.269 | 13.036 | 13.070 | 3.82× | 71.52× | 70.24× | 71.00× | 20/20 |
| fence-long | 11212 | 64 | 0.141 | 0.129 | 0.876 | 0.824 | 1.151 | 0.91× | 5.97× | 5.48× | 7.44× | 20/20 |
| late-defs | 5430 | 73 | 3.402 | 3.385 | 24.570 | 3.336 | 3.120 | 0.95× | 7.02× | 1.00× | 0.95× | 5/20 |
| short-paragraphs | 6943 | 52 | 0.096 | 0.090 | 4.735 | 0.308 | 0.331 | 0.96× | 48.34× | 3.10× | 3.26× | 20/20 |

### Additional rail workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| cue-review | 6355 | 79 | 0.536 | 0.619 | 8.922 | 9.045 | 9.006 | 1.10× | 17.40× | 16.51× | 16.46× | 20/20 |
| last-bus | 324 | 107 | 0.749 | 1.007 | 2.244 | 1.103 | 1.133 | 1.25× | 2.75× | 1.46× | 1.48× | 20/20 |
| transfer-guide | 2953 | 94 | 2.269 | 2.159 | 8.345 | 9.149 | 8.925 | 0.97× | 3.78× | 3.92× | 3.86× | 20/20 |
| departure-board | 14087 | 103 | 1.789 | 1.640 | 55.962 | 57.840 | 57.506 | 0.91× | 30.07× | 30.74× | 31.02× | 20/20 |
| dispatch-log | 8472 | 63 | 0.123 | 0.156 | 6.198 | 0.428 | 0.452 | 1.27× | 51.34× | 3.38× | 3.46× | 20/20 |
| display-preview | 8894 | 71 | 0.250 | 0.248 | 1.257 | 0.456 | 0.487 | 1.12× | 6.25× | 2.15× | 2.07× | 20/20 |
| inspections | 3755 | 217 | 1.560 | 1.440 | 23.451 | 24.169 | 31.059 | 0.95× | 15.00× | 15.21× | 18.90× | 20/20 |

## Full HTML through parse()

The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran 12 measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.

| Input | Verified prefixes | Stock ms | Previous ms | Current ms | vs stock | vs previous | Wins vs stock | Wins vs previous | Current p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 7.625 | 0.871 | 0.658 | 11.96× | 1.26× | 12/12 | 10/12 | 23.00 |
| table-500 | 72 | 79.007 | 3.725 | 3.530 | 21.55× | 1.02× | 12/12 | 6/12 | 93.88 |
| table-random-200 | 83 | 42.063 | 1.888 | 2.085 | 19.84× | 0.93× | 12/12 | 3/12 | 44.42 |
| plain-long | 64 | 4.815 | 0.297 | 0.286 | 16.80× | 1.04× | 12/12 | 10/12 | 7.37 |
| rich-long | 64 | 9.297 | 0.672 | 0.352 | 26.28× | 1.89× | 12/12 | 12/12 | 8.75 |
| fence-long | 64 | 1.639 | 0.401 | 0.498 | 3.38× | 0.98× | 12/12 | 5/12 | 24.04 |
| late-defs | 73 | 16.268 | 2.258 | 2.519 | 6.84× | 0.91× | 12/12 | 2/12 | 58.17 |
| short-paragraphs | 52 | 4.256 | 0.328 | 0.330 | 12.82× | 1.04× | 12/12 | 8/12 | 9.54 |
| cue-review | 79 | 9.477 | 0.845 | 0.794 | 11.86× | 1.07× | 12/12 | 7/12 | 24.50 |
| last-bus | 107 | 1.219 | 0.505 | 0.473 | 2.61× | 1.06× | 12/12 | 9/12 | 19.50 |
| transfer-guide | 94 | 9.028 | 2.415 | 2.406 | 3.63× | 1.00× | 12/12 | 6/12 | 171.29 |
| departure-board | 103 | 52.265 | 3.430 | 3.481 | 15.08× | 0.93× | 12/12 | 4/12 | 69.54 |
| dispatch-log | 63 | 4.621 | 0.295 | 0.279 | 16.55× | 1.08× | 12/12 | 10/12 | 7.54 |
| display-preview | 71 | 1.030 | 0.308 | 0.297 | 3.45× | 0.99× | 12/12 | 5/12 | 7.63 |
| inspections | 217 | 15.608 | 1.262 | 1.256 | 12.45× | 0.99× | 12/12 | 6/12 | 14.00 |

[Raw HTML timings](html.json) · [HTML metrics](html-summary.json)

## Prefix agreement and reuse

Full checks include the array metadata. Payload compares only array elements. Links compares the link dictionary. End compares the final payload after an explicit close where available. Raw split checks use a fresh splitter as their own reference.

| Arm | Full checks | Payload | Links | End payload | Full inputs | Lexer units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 1267 | 5223468 |
| previous | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 38 | 174576 |
| incremental | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 26 | 161840 |
| vecto | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 729 | 4272115 |
| vecto-main | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 729 | 4272115 |
| hawk | 0/1267 | 1201/1267 | 0/1267 | 15/15 | 874 | 4361118 |
| qwen-cli | 0/1267 | 1163/1267 | 0/1267 | 13/15 | — | — |
| qwen-stock | 96/1267 | 1165/1267 | 96/1267 | 14/15 | 627 | 4267084 |
| split-marked | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 618 | 4253297 |
| split | — | 1267/1267 raw | — | — | — | — |

For incremental, the numerator is the number of identical object references on consecutive writes. The denominator counts deeply equal reference blocks or rows at the same position. Inline identity is measured within changing paragraphs at the same array position. Spaces are excluded. Full inputs count writes that sent the entire raw or newline-normalized prefix to Marked. Lexer units include direct inline suffixes and table-cell calls, table recognition probes and block inputs for this library. Conservative fallback is a subset of those writes. The local scanner can revisit text even when Marked input is zero. Wall and CPU times include those scans.

| Input | Blocks | Rows | Inline spans | Full inputs | Fallback | Table updates | Literal updates | Plain groups | Inline calls | Inline units | Table probe units | Lexer units | Full units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 2032/2032 | 223/223 | 98/112 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 1442 | 151622 |
| table-500 | — | 17723/17723 | — | 1 | 0 | 71 | 0 | 0 | 81 | 582 | 30838 | 31823 | 1059714 |
| table-random-200 | 83/83 | 8602/8602 | — | 1 | 0 | 80 | 0 | 0 | 78 | 617 | 14607 | 15600 | 537594 |
| plain-long | — | — | — | 0 | 0 | 0 | 63 | 0 | 0 | 0 | 0 | 0 | 386592 |
| rich-long | — | — | 12120/12126 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 184406 |
| fence-long | 63/63 | — | — | 1 | 0 | 0 | 62 | 0 | 0 | 0 | 0 | 11368 | 364360 |
| late-defs | 2074/2132 | — | — | 3 | 2 | 0 | 1 | 0 | 0 | 0 | 0 | 20532 | 208029 |
| short-paragraphs | 2526/2526 | — | — | 0 | 0 | 0 | 0 | 52 | 0 | 0 | 0 | 0 | 183964 |
| cue-review | — | — | 7364/7368 | 1 | 0 | 0 | 0 | 0 | 51 | 7759 | 0 | 8004 | 244965 |
| last-bus | 201/201 | — | 46/48 | 0 | 0 | 0 | 37 | 0 | 0 | 0 | 0 | 1870 | 16476 |
| transfer-guide | 1971/2271 | — | 0/73 | 12 | 12 | 0 | 0 | 0 | 0 | 0 | 0 | 27718 | 142347 |
| departure-board | 102/102 | 13270/13270 | — | 1 | 0 | 102 | 0 | 0 | 560 | 6071 | 16526 | 23046 | 745981 |
| dispatch-log | 1932/1932 | — | 0/1 | 0 | 0 | 0 | 17 | 44 | 0 | 0 | 0 | 0 | 252964 |
| display-preview | 218/218 | — | — | 1 | 0 | 0 | 68 | 0 | 0 | 0 | 0 | 9179 | 339909 |
| inspections | 1/1 | — | — | 5 | 0 | 0 | 122 | 0 | 0 | 0 | 0 | 11258 | 404545 |

## Per-case results

Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.

### mixed-gfm

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 7.615 | 9.546 | 241.08 | 0.001 | 5.44 | 1.21 | 0/2032 | 0/223 | 61 |
| previous | 0.575 | 1.578 | 22.71 | 0.000 | 2.17 | 1.07 | 2032/2032 | 223/223 | 1 |
| incremental | 0.389 | 1.308 | 21.46 | 0.000 | 2.01 | 1.02 | 2032/2032 | 223/223 | 0 |
| vecto | 0.601 | 1.605 | 20.33 | 0.000 | 2.05 | 1.00 | 2024/2032 | 222/223 | 1 |
| vecto-main | 0.637 | 1.660 | 25.38 | 0.000 | 2.13 | 1.02 | 2024/2032 | 222/223 | 1 |
| hawk | 1.018 | 2.098 | 29.88 | 0.415 | 2.74 | 1.16 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 1.251 | 2.537 | 45.54 | 0.000 | 2.26 | 1.22 | 2030/2032 | 222/223 | — |
| qwen-stock | 0.827 | 1.938 | 22.54 | 0.000 | 2.08 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 1.670 | 2.783 | 45.50 | 0.000 | 3.06 | 1.07 | 2031/2032 | 222/223 | 0 |
| split | 0.975 | 1.984 | 25.21 | 0.000 | 1.70 | 0.75 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 90.457 | 100.240 | 2444.96 | 0.001 | 16.22 | 1.99 | — | 0/17723 | 72 |
| previous | 1.411 | 3.494 | 40.00 | 0.001 | 2.68 | 0.89 | — | 17723/17723 | 1 |
| incremental | 1.410 | 4.428 | 43.67 | 0.001 | 2.60 | 0.89 | — | 17723/17723 | 1 |
| vecto | 90.129 | 98.791 | 2525.75 | 0.001 | 16.61 | 2.01 | — | 0/17723 | 72 |
| vecto-main | 89.312 | 96.614 | 2414.54 | 0.001 | 16.24 | 2.02 | — | 0/17723 | 72 |
| hawk | 91.080 | 99.426 | 2429.12 | 4.306 | 16.29 | 2.01 | — | 0/17723 | 72 |
| qwen-cli | 139.801 | 182.363 | 4131.92 | 0.000 | 62.45 | 47.47 | — | 0/17723 | — |
| qwen-stock | 90.267 | 96.591 | 2434.58 | 0.001 | 16.64 | 2.00 | — | 0/17723 | 72 |
| split-marked | 117.938 | 126.264 | 3113.54 | 0.001 | 16.07 | 2.06 | — | 0/17723 | 72 |
| split | 27.280 | 35.490 | 713.21 | 0.000 | 4.65 | 0.51 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 40.459 | 45.225 | 920.58 | 0.000 | 9.38 | 1.46 | 0/83 | 0/8602 | 83 |
| previous | 0.975 | 4.112 | 38.25 | 0.001 | 2.69 | 0.99 | 83/83 | 8602/8602 | 1 |
| incremental | 0.961 | 3.772 | 41.04 | 0.001 | 2.63 | 1.01 | 83/83 | 8602/8602 | 1 |
| vecto | 39.256 | 44.832 | 916.12 | 0.001 | 9.20 | 1.47 | 83/83 | 200/8602 | 1 |
| vecto-main | 39.060 | 43.547 | 907.58 | 0.001 | 9.22 | 1.48 | 83/83 | 200/8602 | 1 |
| hawk | 41.123 | 46.493 | 941.83 | 1.620 | 9.36 | 1.47 | 0/83 | 0/8602 | 83 |
| qwen-cli | 57.767 | 74.733 | 1252.33 | 0.000 | 34.25 | 23.20 | 83/83 | 200/8602 | — |
| qwen-stock | 41.283 | 45.979 | 916.00 | 0.000 | 9.22 | 1.48 | 83/83 | 200/8602 | 1 |
| split-marked | 54.291 | 59.595 | 1226.29 | 0.000 | 9.33 | 1.52 | 83/83 | 200/8602 | 0 |
| split | 12.849 | 17.655 | 287.75 | 0.000 | 4.99 | 0.72 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 5.872 | 10.088 | 176.29 | 0.000 | 1.52 | 0.70 | — | — | 64 |
| previous | 0.103 | 0.177 | 1.42 | 0.001 | 0.51 | 0.34 | — | — | 1 |
| incremental | 0.079 | 0.090 | 1.50 | 0.000 | 0.21 | 0.02 | — | — | 0 |
| vecto | 6.089 | 10.215 | 183.50 | 0.001 | 1.54 | 0.72 | — | — | 64 |
| vecto-main | 6.251 | 10.306 | 183.25 | 0.001 | 1.58 | 0.73 | — | — | 64 |
| hawk | 5.939 | 10.363 | 180.63 | 0.279 | 1.54 | 0.71 | — | — | 64 |
| qwen-cli | 1.534 | 5.732 | 53.79 | 0.000 | 0.48 | 0.02 | — | — | — |
| qwen-stock | 6.793 | 10.611 | 204.96 | 0.000 | 1.56 | 0.71 | — | — | 64 |
| split-marked | 9.809 | 13.768 | 301.46 | 0.000 | 2.08 | 0.75 | — | — | 64 |
| split | 3.771 | 7.933 | 114.96 | 0.000 | 1.82 | 0.64 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 13.269 | 15.809 | 408.96 | 0.001 | 5.15 | 0.92 | — | — | 64 |
| previous | 0.756 | 2.878 | 37.58 | 0.001 | 1.29 | 0.59 | — | — | 1 |
| incremental | 0.186 | 0.320 | 4.83 | 0.000 | 0.50 | 0.12 | — | — | 0 |
| vecto | 13.036 | 15.680 | 405.29 | 0.001 | 5.16 | 0.93 | — | — | 64 |
| vecto-main | 13.070 | 16.404 | 410.79 | 0.001 | 5.13 | 0.94 | — | — | 64 |
| hawk | 12.541 | 15.342 | 388.96 | 0.560 | 5.15 | 0.92 | — | — | 64 |
| qwen-cli | 14.144 | 17.802 | 424.83 | 0.001 | 6.22 | 3.33 | — | — | — |
| qwen-stock | 13.168 | 15.898 | 405.71 | 0.001 | 5.17 | 0.92 | — | — | 64 |
| split-marked | 15.157 | 18.086 | 466.96 | 0.000 | 5.19 | 0.96 | — | — | 64 |
| split | 2.308 | 5.489 | 67.25 | 0.000 | 1.43 | 0.63 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.876 | 3.576 | 29.75 | 0.000 | 1.00 | 0.43 | 0/63 | — | 64 |
| previous | 0.129 | 0.188 | 4.58 | 0.000 | 0.55 | 0.41 | 63/63 | — | 1 |
| incremental | 0.141 | 0.318 | 4.21 | 0.000 | 0.68 | 0.42 | 63/63 | — | 1 |
| vecto | 0.824 | 3.497 | 26.29 | 0.001 | 0.94 | 0.40 | 63/63 | — | 1 |
| vecto-main | 1.151 | 3.832 | 40.37 | 0.001 | 0.95 | 0.41 | 63/63 | — | 1 |
| hawk | 0.933 | 3.622 | 32.79 | 0.117 | 1.02 | 0.43 | 0/63 | — | 64 |
| qwen-cli | 3.277 | 5.963 | 105.50 | 0.000 | 0.74 | 0.48 | 63/63 | — | — |
| qwen-stock | 1.600 | 4.370 | 50.92 | 0.000 | 0.92 | 0.40 | 63/63 | — | 1 |
| split-marked | 3.658 | 6.436 | 110.46 | 0.000 | 2.03 | 0.68 | 63/63 | — | 0 |
| split | 2.984 | 5.667 | 95.87 | 0.000 | 1.31 | 0.36 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 24.570 | 30.186 | 646.38 | 0.001 | 5.53 | 1.20 | 0/2132 | — | 73 |
| previous | 3.385 | 5.896 | 102.12 | 0.001 | 4.54 | 1.24 | 2074/2132 | — | 3 |
| incremental | 3.402 | 6.234 | 103.13 | 0.001 | 4.24 | 1.28 | 2074/2132 | — | 3 |
| vecto | 3.336 | 6.190 | 96.25 | 0.001 | 4.34 | 1.15 | 2067/2132 | — | 3 |
| vecto-main | 3.120 | 5.540 | 82.50 | 0.001 | 4.99 | 1.21 | 2067/2132 | — | 3 |
| hawk | 3.403 | 5.967 | 106.58 | 1.245 | 4.58 | 1.18 | 1989/2132 | — | 2 |
| qwen-cli | 4.493 | 6.989 | 125.29 | 0.000 | 5.08 | 1.87 | 2072/2132 | — | — |
| qwen-stock | 3.615 | 6.011 | 92.50 | 0.000 | 4.35 | 1.16 | 2072/2132 | — | 3 |
| split-marked | 7.592 | 14.359 | 202.67 | 0.000 | 5.16 | 1.28 | 2072/2132 | — | 2 |
| split | 4.148 | 7.769 | 123.46 | 0.000 | 4.87 | 0.88 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 4.735 | 7.097 | 167.50 | 0.000 | 4.57 | 0.85 | 0/2526 | — | 52 |
| previous | 0.090 | 0.095 | 2.08 | 0.000 | 0.38 | 0.06 | 2526/2526 | — | 0 |
| incremental | 0.096 | 0.137 | 2.79 | 0.000 | 0.32 | 0.07 | 2526/2526 | — | 0 |
| vecto | 0.308 | 0.456 | 9.92 | 0.000 | 1.57 | 0.78 | 2526/2526 | — | 1 |
| vecto-main | 0.331 | 0.478 | 12.58 | 0.000 | 1.50 | 0.79 | 2526/2526 | — | 1 |
| hawk | 0.550 | 2.375 | 24.00 | 0.298 | 1.83 | 0.96 | 2425/2526 | — | 2 |
| qwen-cli | 0.797 | 2.838 | 42.96 | 0.000 | 1.53 | 0.86 | 2526/2526 | — | — |
| qwen-stock | 0.643 | 2.460 | 24.63 | 0.000 | 1.59 | 0.95 | 2526/2526 | — | 1 |
| split-marked | 1.595 | 3.425 | 56.54 | 0.000 | 2.57 | 0.87 | 2526/2526 | — | 0 |
| split | 1.067 | 2.994 | 38.00 | 0.000 | 1.46 | 0.65 | — | — | — |

### cue-review

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 8.922 | 10.553 | 220.00 | 0.000 | 6.10 | 1.54 | — | — | 79 |
| previous | 0.619 | 2.390 | 30.08 | 0.000 | 2.77 | 1.50 | — | — | 2 |
| incremental | 0.536 | 2.343 | 23.21 | 0.000 | 2.28 | 1.29 | — | — | 1 |
| vecto | 9.045 | 10.867 | 216.12 | 0.001 | 6.11 | 1.56 | — | — | 79 |
| vecto-main | 9.006 | 10.927 | 210.50 | 0.001 | 6.10 | 1.57 | — | — | 79 |
| hawk | 8.902 | 10.512 | 202.75 | 0.389 | 6.14 | 1.55 | — | — | 79 |
| qwen-cli | 9.576 | 11.985 | 214.83 | 0.000 | 6.52 | 3.18 | — | — | — |
| qwen-stock | 9.235 | 10.950 | 222.17 | 0.000 | 6.12 | 1.55 | — | — | 79 |
| split-marked | 10.706 | 12.268 | 248.96 | 0.000 | 6.09 | 1.60 | — | — | 79 |
| split | 1.724 | 3.522 | 44.42 | 0.000 | 2.12 | 0.67 | — | — | — |

### last-bus

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 2.244 | 3.718 | 66.71 | 0.000 | 4.27 | 1.84 | 0/201 | — | 107 |
| previous | 1.007 | 2.348 | 35.83 | 0.001 | 1.93 | 0.99 | 201/201 | — | 7 |
| incremental | 0.749 | 2.147 | 28.71 | 0.000 | 1.90 | 0.99 | 201/201 | — | 0 |
| vecto | 1.103 | 2.450 | 29.71 | 0.001 | 3.12 | 1.57 | 190/201 | — | 25 |
| vecto-main | 1.133 | 2.583 | 28.88 | 0.001 | 3.22 | 1.58 | 190/201 | — | 25 |
| hawk | 1.910 | 3.393 | 44.83 | 0.093 | 3.99 | 1.72 | 44/201 | — | 81 |
| qwen-cli | 1.300 | 2.979 | 32.71 | 0.000 | 3.13 | 1.71 | 197/201 | — | — |
| qwen-stock | 0.992 | 2.438 | 26.87 | 0.000 | 3.00 | 1.55 | 197/201 | — | 25 |
| split-marked | 2.014 | 3.683 | 54.71 | 0.000 | 3.90 | 1.62 | 198/201 | — | 24 |
| split | 0.975 | 2.471 | 22.00 | 0.000 | 2.79 | 1.33 | — | — | — |

### transfer-guide

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 8.345 | 11.071 | 172.08 | 0.000 | 5.13 | 0.90 | 0/2271 | — | 94 |
| previous | 2.159 | 4.095 | 152.87 | 0.000 | 3.18 | 0.91 | 1971/2271 | — | 12 |
| incremental | 2.269 | 4.295 | 153.42 | 0.000 | 3.18 | 0.91 | 1971/2271 | — | 12 |
| vecto | 9.149 | 11.631 | 180.83 | 0.001 | 5.15 | 0.92 | 0/2271 | — | 94 |
| vecto-main | 8.925 | 10.873 | 178.96 | 0.001 | 5.19 | 0.93 | 0/2271 | — | 94 |
| hawk | 1.332 | 3.224 | 23.79 | 0.319 | 2.55 | 0.91 | 2091/2271 | — | 4 |
| qwen-cli | 11.109 | 14.216 | 228.46 | 0.000 | 6.00 | 3.52 | 0/2271 | — | — |
| qwen-stock | 8.469 | 10.537 | 176.75 | 0.000 | 5.14 | 0.91 | 0/2271 | — | 94 |
| split-marked | 11.905 | 15.251 | 248.67 | 0.000 | 5.13 | 0.98 | 0/2271 | — | 94 |
| split | 3.431 | 5.797 | 67.92 | 0.000 | 4.95 | 0.72 | — | — | — |

### departure-board

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 55.962 | 60.449 | 1075.00 | 0.001 | 8.61 | 1.38 | 0/102 | 0/13270 | 103 |
| previous | 1.640 | 6.873 | 50.08 | 0.001 | 3.21 | 1.21 | 102/102 | 13270/13270 | 1 |
| incremental | 1.789 | 6.770 | 49.29 | 0.001 | 3.19 | 1.21 | 102/102 | 13270/13270 | 1 |
| vecto | 57.840 | 62.825 | 1131.25 | 0.001 | 8.69 | 1.39 | 0/102 | 0/13270 | 103 |
| vecto-main | 57.506 | 63.410 | 1155.04 | 0.001 | 8.64 | 1.40 | 0/102 | 0/13270 | 103 |
| hawk | 55.989 | 62.023 | 1146.46 | 1.879 | 9.01 | 1.37 | 0/102 | 0/13270 | 103 |
| qwen-cli | 85.016 | 111.917 | 1687.12 | 0.000 | 49.66 | 29.26 | 102/102 | 0/13270 | — |
| qwen-stock | 58.765 | 63.150 | 1138.92 | 0.001 | 8.63 | 1.39 | 102/102 | 0/13270 | 1 |
| split-marked | 71.931 | 78.113 | 1381.75 | 0.000 | 9.34 | 1.54 | 102/102 | 0/13270 | 0 |
| split | 16.700 | 22.693 | 323.96 | 0.000 | 4.58 | 0.62 | — | — | — |

### dispatch-log

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.198 | 11.290 | 202.58 | 0.000 | 3.94 | 0.84 | 0/1932 | — | 63 |
| previous | 0.156 | 0.307 | 9.38 | 0.000 | 1.20 | 0.66 | 1932/1932 | — | 1 |
| incremental | 0.123 | 0.164 | 5.13 | 0.000 | 0.37 | 0.07 | 1932/1932 | — | 0 |
| vecto | 0.428 | 1.023 | 17.25 | 0.001 | 1.63 | 0.77 | 1932/1932 | — | 3 |
| vecto-main | 0.452 | 1.115 | 19.29 | 0.001 | 1.44 | 0.73 | 1932/1932 | — | 3 |
| hawk | 0.879 | 2.527 | 31.83 | 0.317 | 1.80 | 0.96 | 1812/1932 | — | 5 |
| qwen-cli | 1.170 | 5.466 | 41.50 | 0.000 | 1.52 | 0.86 | 1932/1932 | — | — |
| qwen-stock | 1.010 | 3.026 | 28.50 | 0.000 | 1.66 | 0.95 | 1932/1932 | — | 3 |
| split-marked | 1.938 | 6.425 | 65.33 | 0.000 | 2.44 | 0.85 | 1932/1932 | — | 2 |
| split | 1.074 | 2.697 | 27.92 | 0.000 | 1.54 | 0.65 | — | — | — |

### display-preview

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.257 | 5.133 | 49.75 | 0.000 | 2.25 | 0.77 | 0/218 | — | 71 |
| previous | 0.248 | 0.443 | 21.25 | 0.001 | 1.34 | 0.70 | 218/218 | — | 1 |
| incremental | 0.250 | 0.549 | 19.00 | 0.000 | 1.16 | 0.71 | 218/218 | — | 1 |
| vecto | 0.456 | 1.153 | 19.00 | 0.001 | 1.64 | 0.73 | 218/218 | — | 1 |
| vecto-main | 0.487 | 1.075 | 20.29 | 0.001 | 1.49 | 0.74 | 218/218 | — | 1 |
| hawk | 1.115 | 4.766 | 40.25 | 0.090 | 2.19 | 0.78 | 78/218 | — | 32 |
| qwen-cli | 1.793 | 5.687 | 62.17 | 0.000 | 1.49 | 0.97 | 218/218 | — | — |
| qwen-stock | 0.899 | 2.949 | 34.71 | 0.001 | 1.58 | 0.73 | 218/218 | — | 1 |
| split-marked | 1.768 | 5.732 | 65.08 | 0.000 | 2.15 | 0.79 | 218/218 | — | 0 |
| split | 1.388 | 5.229 | 40.46 | 0.000 | 1.77 | 0.67 | — | — | — |

### inspections

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 23.451 | 45.979 | 221.79 | 0.001 | 5.29 | 0.97 | 0/1 | — | 217 |
| previous | 1.440 | 4.027 | 21.63 | 0.001 | 3.35 | 0.93 | 1/1 | — | 5 |
| incremental | 1.560 | 4.228 | 23.75 | 0.000 | 3.21 | 0.93 | 1/1 | — | 5 |
| vecto | 24.169 | 31.587 | 227.58 | 0.001 | 5.31 | 0.99 | 0/1 | — | 217 |
| vecto-main | 31.059 | 33.753 | 284.92 | 0.001 | 5.31 | 1.00 | 0/1 | — | 217 |
| hawk | 26.964 | 31.593 | 241.63 | 0.408 | 5.19 | 0.98 | 0/1 | — | 217 |
| qwen-cli | 27.678 | 29.547 | 255.04 | 0.000 | 12.32 | 7.22 | 0/1 | — | — |
| qwen-stock | 25.338 | 35.775 | 251.25 | 0.001 | 5.34 | 0.98 | 0/1 | — | 217 |
| split-marked | 41.130 | 71.887 | 394.04 | 0.000 | 5.40 | 0.99 | 0/1 | — | 217 |
| split | 17.046 | 25.365 | 153.08 | 0.000 | 4.99 | 0.74 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
