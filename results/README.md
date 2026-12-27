# Incremental Marked benchmark

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 20 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

[Mixed Markdown and chunk-size analysis](../BENCHMARK.md#mixed-markdown)

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the pre-optimization build](https://github.com/himself65/marked-incremental/commit/bc84fdff0a9c0bed57b880753447e4c622f13448). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

### Original workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.307 | 0.525 | 6.745 | 0.553 | 0.561 | 1.73× | 21.07× | 1.76× | 1.83× | 20/20 |
| table-500 | 29034 | 72 | 0.824 | 0.812 | 52.065 | 51.538 | 51.850 | 0.99× | 63.44× | 62.88× | 63.08× | 20/20 |
| table-random-200 | 12149 | 83 | 0.562 | 0.572 | 25.917 | 25.284 | 25.418 | 0.99× | 46.20× | 45.88× | 45.73× | 20/20 |
| plain-long | 11896 | 64 | 0.047 | 0.052 | 3.864 | 3.859 | 3.871 | 1.11× | 82.17× | 83.72× | 82.21× | 20/20 |
| rich-long | 5675 | 64 | 0.095 | 0.345 | 6.664 | 6.693 | 6.913 | 3.66× | 71.17× | 70.57× | 73.42× | 20/20 |
| fence-long | 11212 | 64 | 0.062 | 0.062 | 0.505 | 0.483 | 0.660 | 0.98× | 8.14× | 7.89× | 10.72× | 20/20 |
| late-defs | 5430 | 73 | 1.193 | 1.637 | 13.556 | 1.858 | 1.950 | 1.35× | 10.88× | 1.41× | 1.50× | 20/20 |
| short-paragraphs | 6943 | 52 | 0.068 | 0.064 | 3.477 | 0.216 | 0.226 | 0.98× | 53.93× | 3.34× | 3.43× | 20/20 |

### Additional rail workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| cue-review | 6355 | 79 | 0.335 | 0.355 | 6.248 | 6.258 | 6.429 | 1.02× | 18.32× | 18.54× | 19.11× | 20/20 |
| last-bus | 324 | 107 | 0.375 | 0.402 | 1.090 | 0.570 | 0.571 | 1.10× | 2.93× | 1.49× | 1.57× | 20/20 |
| transfer-guide | 2953 | 94 | 0.974 | 1.416 | 5.544 | 5.934 | 5.748 | 1.43× | 5.72× | 5.96× | 5.88× | 20/20 |
| departure-board | 14087 | 103 | 0.946 | 0.935 | 33.718 | 33.706 | 33.403 | 0.99× | 35.79× | 35.62× | 35.48× | 20/20 |
| dispatch-log | 8472 | 63 | 0.075 | 0.088 | 4.115 | 0.264 | 0.272 | 1.18× | 55.49× | 3.48× | 3.65× | 20/20 |
| display-preview | 8894 | 71 | 0.119 | 0.107 | 0.702 | 0.260 | 0.269 | 0.91× | 5.99× | 2.28× | 2.27× | 20/20 |
| inspections | 3755 | 217 | 0.871 | 0.862 | 14.562 | 15.262 | 15.947 | 0.99× | 16.77× | 17.00× | 18.75× | 20/20 |

## Full HTML through parse()

The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran 12 measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.

| Input | Verified prefixes | Stock ms | Previous ms | Current ms | vs stock | vs previous | Wins vs stock | Wins vs previous | Current p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 5.838 | 0.611 | 0.465 | 12.39× | 1.34× | 12/12 | 11/12 | 14.88 |
| table-500 | 72 | 59.118 | 2.773 | 2.768 | 21.49× | 1.02× | 12/12 | 7/12 | 61.46 |
| table-random-200 | 83 | 29.595 | 1.433 | 1.478 | 19.95× | 0.98× | 12/12 | 3/12 | 27.21 |
| plain-long | 64 | 3.836 | 0.225 | 0.222 | 17.36× | 1.02× | 12/12 | 11/12 | 5.79 |
| rich-long | 64 | 6.911 | 0.496 | 0.278 | 24.92× | 1.80× | 12/12 | 12/12 | 6.50 |
| fence-long | 64 | 1.158 | 0.291 | 0.293 | 3.99× | 1.01× | 12/12 | 7/12 | 6.25 |
| late-defs | 73 | 12.521 | 1.739 | 1.342 | 9.42× | 1.31× | 12/12 | 11/12 | 24.33 |
| short-paragraphs | 52 | 3.267 | 0.226 | 0.223 | 14.81× | 1.00× | 12/12 | 6/12 | 6.79 |
| cue-review | 79 | 6.440 | 0.515 | 0.520 | 12.51× | 1.01× | 12/12 | 6/12 | 12.21 |
| last-bus | 107 | 0.819 | 0.324 | 0.292 | 2.81× | 1.10× | 12/12 | 11/12 | 13.04 |
| transfer-guide | 94 | 5.757 | 1.553 | 1.140 | 5.14× | 1.37× | 12/12 | 11/12 | 41.92 |
| departure-board | 103 | 38.673 | 2.435 | 2.436 | 15.81× | 1.01× | 12/12 | 8/12 | 37.83 |
| dispatch-log | 63 | 3.863 | 0.235 | 0.229 | 16.73× | 1.02× | 12/12 | 12/12 | 6.33 |
| display-preview | 71 | 0.879 | 0.258 | 0.253 | 3.47× | 1.01× | 12/12 | 9/12 | 5.63 |
| inspections | 217 | 14.084 | 1.115 | 1.112 | 12.68× | 1.00× | 12/12 | 6/12 | 12.25 |

[Raw HTML timings](html.json) · [HTML metrics](html-summary.json)

## Prefix agreement and reuse

Full checks include the array metadata. Payload compares only array elements. Links compares the link dictionary. End compares the final payload after an explicit close where available. Raw split checks use a fresh splitter as their own reference.

| Arm | Full checks | Payload | Links | End payload | Full inputs | Lexer units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 1267 | 5223468 |
| previous | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 38 | 174576 |
| incremental | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 8 | 143997 |
| vecto | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 729 | 4272115 |
| vecto-main | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 729 | 4272115 |
| hawk | 0/1267 | 1201/1267 | 0/1267 | 15/15 | 874 | 4361118 |
| qwen-cli | 0/1267 | 1163/1267 | 0/1267 | 13/15 | — | — |
| qwen-stock | 96/1267 | 1165/1267 | 96/1267 | 14/15 | 627 | 4267084 |
| split-marked | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 618 | 4253297 |
| split | — | 1267/1267 raw | — | — | — | — |

For incremental, the numerator is the number of identical object references on consecutive writes. The denominator counts deeply equal reference blocks or rows at the same position. Inline identity is measured within changing paragraphs at the same array position. Spaces are excluded. Full inputs count writes that sent the entire raw or newline-normalized prefix to Marked. Lexer units include direct inline suffixes and table-cell calls, table recognition probes and block inputs for this library. Recoveries revisit document-wide references. Rebindings preserve the stable block structure during a recovery. The local scanner can revisit text even when Marked input is zero. Wall and CPU times include those scans.

| Input | Blocks | Rows | Inline spans | Full inputs | Recoveries | Rebindings | Table updates | Literal updates | Plain groups | Inline calls | Inline units | Table probe units | Lexer units | Full units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 2032/2032 | 223/223 | 98/112 | 0 | 0 | 0 | 2 | 0 | 0 | 0 | 0 | 0 | 1442 | 151622 |
| table-500 | — | 17723/17723 | — | 1 | 0 | 0 | 71 | 0 | 0 | 81 | 582 | 30838 | 31823 | 1059714 |
| table-random-200 | 83/83 | 8602/8602 | — | 0 | 0 | 0 | 80 | 0 | 0 | 78 | 617 | 14607 | 15545 | 537594 |
| plain-long | — | — | — | 0 | 0 | 0 | 0 | 63 | 0 | 0 | 0 | 0 | 0 | 386592 |
| rich-long | — | — | 12120/12126 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 184406 |
| fence-long | 63/63 | — | — | 0 | 0 | 0 | 0 | 62 | 0 | 0 | 0 | 0 | 11349 | 364360 |
| late-defs | 2130/2132 | — | — | 0 | 2 | 2 | 0 | 1 | 0 | 113 | 4221 | 0 | 13896 | 208029 |
| short-paragraphs | 2526/2526 | — | — | 0 | 0 | 0 | 0 | 0 | 52 | 0 | 0 | 0 | 0 | 183964 |
| cue-review | — | — | 7364/7368 | 0 | 0 | 0 | 0 | 0 | 0 | 52 | 8004 | 0 | 8004 | 244965 |
| last-bus | 201/201 | — | 46/48 | 0 | 0 | 0 | 0 | 40 | 0 | 0 | 0 | 0 | 1870 | 16476 |
| transfer-guide | 2263/2271 | — | 0/73 | 2 | 12 | 10 | 0 | 0 | 0 | 130 | 10226 | 0 | 16691 | 142347 |
| departure-board | 102/102 | 13270/13270 | — | 0 | 0 | 0 | 102 | 0 | 0 | 560 | 6071 | 16526 | 23022 | 745981 |
| dispatch-log | 1932/1932 | — | 0/1 | 0 | 0 | 0 | 0 | 17 | 44 | 0 | 0 | 0 | 0 | 252964 |
| display-preview | 218/218 | — | — | 0 | 0 | 0 | 0 | 68 | 0 | 0 | 0 | 0 | 9097 | 339909 |
| inspections | 1/1 | — | — | 5 | 0 | 0 | 0 | 122 | 0 | 0 | 0 | 0 | 11258 | 404545 |

## Per-case results

Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.

### mixed-gfm

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.745 | 7.841 | 238.63 | 0.000 | 5.43 | 1.21 | 0/2032 | 0/223 | 61 |
| previous | 0.525 | 1.494 | 22.25 | 0.000 | 2.04 | 1.07 | 2032/2032 | 223/223 | 1 |
| incremental | 0.307 | 1.102 | 19.08 | 0.000 | 1.97 | 1.03 | 2032/2032 | 223/223 | 0 |
| vecto | 0.553 | 1.385 | 20.62 | 0.000 | 2.05 | 1.00 | 2024/2032 | 222/223 | 1 |
| vecto-main | 0.561 | 1.664 | 21.46 | 0.001 | 2.41 | 1.02 | 2024/2032 | 222/223 | 1 |
| hawk | 0.906 | 1.858 | 28.08 | 0.348 | 2.74 | 1.16 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 0.919 | 1.853 | 29.83 | 0.000 | 2.25 | 1.22 | 2030/2032 | 222/223 | — |
| qwen-stock | 0.701 | 1.577 | 20.04 | 0.000 | 2.09 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 1.451 | 2.358 | 37.04 | 0.000 | 3.06 | 1.07 | 2031/2032 | 222/223 | 0 |
| split | 0.873 | 1.740 | 23.08 | 0.000 | 1.70 | 0.75 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 52.065 | 59.993 | 1363.04 | 0.000 | 16.25 | 1.99 | — | 0/17723 | 72 |
| previous | 0.812 | 0.859 | 19.17 | 0.000 | 2.87 | 0.92 | — | 17723/17723 | 1 |
| incremental | 0.824 | 1.181 | 21.21 | 0.000 | 2.55 | 0.89 | — | 17723/17723 | 1 |
| vecto | 51.538 | 59.158 | 1360.92 | 0.001 | 16.56 | 2.01 | — | 0/17723 | 72 |
| vecto-main | 51.850 | 59.178 | 1370.67 | 0.001 | 16.65 | 2.02 | — | 0/17723 | 72 |
| hawk | 51.460 | 59.234 | 1364.83 | 2.561 | 16.23 | 2.00 | — | 0/17723 | 72 |
| qwen-cli | 75.056 | 105.947 | 2642.33 | 0.000 | 60.36 | 47.47 | — | 0/17723 | — |
| qwen-stock | 52.916 | 60.492 | 1421.92 | 0.000 | 16.26 | 2.00 | — | 0/17723 | 72 |
| split-marked | 68.682 | 76.743 | 1828.00 | 0.000 | 17.11 | 2.06 | — | 0/17723 | 72 |
| split | 16.221 | 22.644 | 420.42 | 0.000 | 4.51 | 0.51 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 25.917 | 30.593 | 579.04 | 0.000 | 9.35 | 1.46 | 0/83 | 0/8602 | 83 |
| previous | 0.572 | 0.581 | 16.50 | 0.000 | 2.96 | 0.99 | 83/83 | 8602/8602 | 1 |
| incremental | 0.562 | 0.574 | 16.96 | 0.000 | 2.38 | 0.98 | 83/83 | 8602/8602 | 0 |
| vecto | 25.284 | 29.418 | 580.92 | 0.000 | 9.36 | 1.47 | 83/83 | 200/8602 | 1 |
| vecto-main | 25.418 | 29.459 | 578.88 | 0.001 | 9.28 | 1.48 | 83/83 | 200/8602 | 1 |
| hawk | 26.196 | 30.517 | 590.17 | 1.093 | 9.27 | 1.47 | 0/83 | 0/8602 | 83 |
| qwen-cli | 35.526 | 47.242 | 770.54 | 0.000 | 34.13 | 23.20 | 83/83 | 200/8602 | — |
| qwen-stock | 25.889 | 29.804 | 589.63 | 0.000 | 9.24 | 1.48 | 83/83 | 200/8602 | 1 |
| split-marked | 33.941 | 38.206 | 764.62 | 0.000 | 9.38 | 1.52 | 83/83 | 200/8602 | 0 |
| split | 8.458 | 12.168 | 184.46 | 0.000 | 5.00 | 0.72 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 3.864 | 6.878 | 111.50 | 0.000 | 1.66 | 0.70 | — | — | 64 |
| previous | 0.052 | 0.054 | 0.67 | 0.000 | 0.62 | 0.34 | — | — | 1 |
| incremental | 0.047 | 0.049 | 0.75 | 0.000 | 0.19 | 0.03 | — | — | 0 |
| vecto | 3.859 | 6.888 | 111.63 | 0.000 | 1.54 | 0.72 | — | — | 64 |
| vecto-main | 3.871 | 6.955 | 111.87 | 0.000 | 1.58 | 0.73 | — | — | 64 |
| hawk | 4.023 | 7.046 | 112.54 | 0.177 | 1.54 | 0.71 | — | — | 64 |
| qwen-cli | 1.076 | 4.094 | 31.00 | 0.000 | 0.48 | 0.02 | — | — | — |
| qwen-stock | 4.461 | 7.472 | 126.71 | 0.000 | 1.56 | 0.71 | — | — | 64 |
| split-marked | 6.442 | 9.454 | 182.63 | 0.000 | 2.08 | 0.76 | — | — | 64 |
| split | 2.525 | 5.547 | 71.54 | 0.000 | 1.82 | 0.64 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.664 | 8.665 | 191.96 | 0.000 | 5.15 | 0.92 | — | — | 64 |
| previous | 0.345 | 0.352 | 7.75 | 0.000 | 1.28 | 0.59 | — | — | 1 |
| incremental | 0.095 | 0.096 | 1.79 | 0.000 | 0.52 | 0.12 | — | — | 0 |
| vecto | 6.693 | 8.654 | 192.08 | 0.000 | 5.16 | 0.93 | — | — | 64 |
| vecto-main | 6.913 | 8.945 | 198.58 | 0.000 | 5.23 | 0.95 | — | — | 64 |
| hawk | 6.725 | 8.732 | 194.04 | 0.312 | 5.16 | 0.92 | — | — | 64 |
| qwen-cli | 7.171 | 9.572 | 205.50 | 0.000 | 6.18 | 3.35 | — | — | — |
| qwen-stock | 6.839 | 8.750 | 197.25 | 0.000 | 5.17 | 0.92 | — | — | 64 |
| split-marked | 7.935 | 9.909 | 228.12 | 0.000 | 5.11 | 0.96 | — | — | 64 |
| split | 1.312 | 3.281 | 37.25 | 0.000 | 1.43 | 0.63 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.505 | 2.206 | 13.42 | 0.000 | 1.00 | 0.43 | 0/63 | — | 64 |
| previous | 0.062 | 0.065 | 0.67 | 0.000 | 0.55 | 0.41 | 63/63 | — | 1 |
| incremental | 0.062 | 0.064 | 0.63 | 0.000 | 0.49 | 0.37 | 63/63 | — | 0 |
| vecto | 0.483 | 2.175 | 13.25 | 0.000 | 0.94 | 0.40 | 63/63 | — | 1 |
| vecto-main | 0.660 | 2.353 | 18.08 | 0.000 | 0.95 | 0.41 | 63/63 | — | 1 |
| hawk | 0.537 | 2.252 | 13.88 | 0.068 | 1.02 | 0.43 | 0/63 | — | 64 |
| qwen-cli | 1.791 | 3.534 | 49.29 | 0.000 | 1.02 | 0.76 | 63/63 | — | — |
| qwen-stock | 0.935 | 2.630 | 26.38 | 0.000 | 0.92 | 0.40 | 63/63 | — | 1 |
| split-marked | 2.130 | 3.826 | 60.08 | 0.000 | 2.03 | 0.68 | 63/63 | — | 0 |
| split | 1.649 | 3.344 | 47.13 | 0.000 | 1.31 | 0.36 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 13.556 | 16.448 | 307.46 | 0.000 | 5.53 | 1.20 | 0/2132 | — | 73 |
| previous | 1.637 | 3.270 | 25.42 | 0.000 | 4.55 | 1.24 | 2074/2132 | — | 3 |
| incremental | 1.193 | 2.756 | 25.04 | 0.000 | 3.38 | 1.21 | 2130/2132 | — | 0 |
| vecto | 1.858 | 3.371 | 26.46 | 0.000 | 4.23 | 1.12 | 2067/2132 | — | 3 |
| vecto-main | 1.950 | 3.449 | 27.96 | 0.000 | 4.75 | 1.17 | 2067/2132 | — | 3 |
| hawk | 1.964 | 3.398 | 36.54 | 0.747 | 4.59 | 1.17 | 1989/2132 | — | 2 |
| qwen-cli | 2.141 | 3.638 | 30.62 | 0.000 | 4.87 | 1.87 | 2072/2132 | — | — |
| qwen-stock | 1.742 | 3.215 | 25.08 | 0.000 | 4.69 | 1.18 | 2072/2132 | — | 3 |
| split-marked | 3.629 | 6.110 | 58.42 | 0.000 | 5.16 | 1.29 | 2072/2132 | — | 2 |
| split | 2.407 | 4.393 | 38.21 | 0.000 | 4.95 | 0.89 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 3.477 | 5.659 | 126.62 | 0.000 | 4.57 | 0.85 | 0/2526 | — | 52 |
| previous | 0.064 | 0.066 | 1.42 | 0.000 | 0.44 | 0.06 | 2526/2526 | — | 0 |
| incremental | 0.068 | 0.070 | 1.54 | 0.000 | 0.36 | 0.08 | 2526/2526 | — | 0 |
| vecto | 0.216 | 0.232 | 5.25 | 0.000 | 1.67 | 0.78 | 2526/2526 | — | 1 |
| vecto-main | 0.226 | 0.242 | 5.29 | 0.000 | 1.79 | 0.79 | 2526/2526 | — | 1 |
| hawk | 0.376 | 1.782 | 9.00 | 0.220 | 1.78 | 0.96 | 2425/2526 | — | 2 |
| qwen-cli | 0.575 | 1.997 | 14.54 | 0.000 | 1.53 | 0.86 | 2526/2526 | — | — |
| qwen-stock | 0.480 | 1.897 | 13.29 | 0.000 | 1.59 | 0.94 | 2526/2526 | — | 1 |
| split-marked | 1.233 | 2.659 | 35.87 | 0.000 | 2.57 | 0.88 | 2526/2526 | — | 0 |
| split | 0.799 | 2.231 | 24.87 | 0.000 | 1.45 | 0.65 | — | — | — |

### cue-review

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.248 | 7.588 | 137.71 | 0.000 | 6.10 | 1.54 | — | — | 79 |
| previous | 0.355 | 1.617 | 13.79 | 0.000 | 2.77 | 1.50 | — | — | 2 |
| incremental | 0.335 | 1.583 | 12.17 | 0.000 | 2.11 | 0.98 | — | — | 0 |
| vecto | 6.258 | 7.638 | 138.54 | 0.000 | 6.13 | 1.56 | — | — | 79 |
| vecto-main | 6.429 | 7.777 | 141.46 | 0.000 | 6.10 | 1.57 | — | — | 79 |
| hawk | 6.366 | 7.626 | 139.25 | 0.288 | 6.12 | 1.55 | — | — | 79 |
| qwen-cli | 6.704 | 8.505 | 145.42 | 0.000 | 6.54 | 3.18 | — | — | — |
| qwen-stock | 6.380 | 7.665 | 140.92 | 0.000 | 6.12 | 1.55 | — | — | 79 |
| split-marked | 7.393 | 8.716 | 165.87 | 0.000 | 6.12 | 1.60 | — | — | 79 |
| split | 1.255 | 2.615 | 31.92 | 0.000 | 2.11 | 0.67 | — | — | — |

### last-bus

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.090 | 2.032 | 19.29 | 0.000 | 4.29 | 1.84 | 0/201 | — | 107 |
| previous | 0.402 | 1.349 | 17.21 | 0.000 | 1.93 | 0.99 | 201/201 | — | 7 |
| incremental | 0.375 | 1.308 | 16.92 | 0.000 | 1.91 | 1.00 | 201/201 | — | 0 |
| vecto | 0.570 | 1.502 | 13.87 | 0.000 | 3.12 | 1.56 | 190/201 | — | 25 |
| vecto-main | 0.571 | 1.519 | 14.17 | 0.000 | 3.22 | 1.58 | 190/201 | — | 25 |
| hawk | 1.063 | 2.006 | 16.71 | 0.055 | 3.99 | 1.72 | 44/201 | — | 81 |
| qwen-cli | 0.637 | 1.569 | 11.79 | 0.000 | 3.13 | 1.71 | 197/201 | — | — |
| qwen-stock | 0.519 | 1.490 | 10.96 | 0.000 | 3.00 | 1.55 | 197/201 | — | 25 |
| split-marked | 1.036 | 1.981 | 20.96 | 0.000 | 3.90 | 1.62 | 198/201 | — | 24 |
| split | 0.525 | 1.484 | 11.17 | 0.000 | 2.79 | 1.33 | — | — | — |

### transfer-guide

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 5.544 | 6.853 | 111.33 | 0.000 | 5.13 | 0.91 | 0/2271 | — | 94 |
| previous | 1.416 | 2.679 | 113.92 | 0.000 | 3.18 | 0.91 | 1971/2271 | — | 12 |
| incremental | 0.974 | 2.247 | 44.75 | 0.000 | 2.81 | 0.96 | 2263/2271 | — | 2 |
| vecto | 5.934 | 7.495 | 115.13 | 0.000 | 5.15 | 0.92 | 0/2271 | — | 94 |
| vecto-main | 5.748 | 7.133 | 114.08 | 0.000 | 5.16 | 0.93 | 0/2271 | — | 94 |
| hawk | 0.837 | 2.054 | 12.88 | 0.206 | 2.55 | 0.91 | 2091/2271 | — | 4 |
| qwen-cli | 6.976 | 8.372 | 139.08 | 0.000 | 5.97 | 3.52 | 0/2271 | — | — |
| qwen-stock | 5.530 | 6.838 | 111.08 | 0.000 | 5.14 | 0.91 | 0/2271 | — | 94 |
| split-marked | 7.818 | 9.956 | 154.42 | 0.000 | 5.12 | 0.98 | 0/2271 | — | 94 |
| split | 2.350 | 4.252 | 43.38 | 0.000 | 4.96 | 0.73 | — | — | — |

### departure-board

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 33.718 | 38.733 | 609.96 | 0.000 | 8.61 | 1.38 | 0/102 | 0/13270 | 103 |
| previous | 0.935 | 2.359 | 24.50 | 0.000 | 3.20 | 1.21 | 102/102 | 13270/13270 | 1 |
| incremental | 0.946 | 2.324 | 25.21 | 0.000 | 3.19 | 1.20 | 102/102 | 13270/13270 | 0 |
| vecto | 33.706 | 39.088 | 612.92 | 0.001 | 8.65 | 1.39 | 0/102 | 0/13270 | 103 |
| vecto-main | 33.403 | 38.321 | 605.58 | 0.001 | 8.65 | 1.40 | 0/102 | 0/13270 | 103 |
| hawk | 33.422 | 38.252 | 600.79 | 1.158 | 8.96 | 1.38 | 0/102 | 0/13270 | 103 |
| qwen-cli | 48.358 | 65.186 | 823.96 | 0.000 | 36.54 | 29.27 | 102/102 | 0/13270 | — |
| qwen-stock | 34.762 | 39.720 | 626.67 | 0.000 | 8.64 | 1.39 | 102/102 | 0/13270 | 1 |
| split-marked | 43.359 | 48.489 | 789.71 | 0.000 | 9.37 | 1.54 | 102/102 | 0/13270 | 0 |
| split | 9.960 | 14.591 | 175.04 | 0.000 | 4.55 | 0.62 | — | — | — |

### dispatch-log

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 4.115 | 7.937 | 127.54 | 0.000 | 3.93 | 0.84 | 0/1932 | — | 63 |
| previous | 0.088 | 0.089 | 3.67 | 0.000 | 1.34 | 0.66 | 1932/1932 | — | 1 |
| incremental | 0.075 | 0.076 | 2.67 | 0.000 | 0.42 | 0.08 | 1932/1932 | — | 0 |
| vecto | 0.264 | 0.266 | 9.00 | 0.000 | 1.81 | 0.77 | 1932/1932 | — | 3 |
| vecto-main | 0.272 | 0.277 | 9.29 | 0.000 | 1.69 | 0.78 | 1932/1932 | — | 3 |
| hawk | 0.522 | 0.531 | 13.00 | 0.226 | 1.80 | 0.96 | 1812/1932 | — | 5 |
| qwen-cli | 0.712 | 0.716 | 20.21 | 0.000 | 1.67 | 0.86 | 1932/1932 | — | — |
| qwen-stock | 0.651 | 0.665 | 17.37 | 0.000 | 1.67 | 0.95 | 1932/1932 | — | 3 |
| split-marked | 1.139 | 4.433 | 30.42 | 0.000 | 2.45 | 0.85 | 1932/1932 | — | 2 |
| split | 0.697 | 0.704 | 18.29 | 0.000 | 1.54 | 0.65 | — | — | — |

### display-preview

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.702 | 3.165 | 15.58 | 0.000 | 2.40 | 0.77 | 0/218 | — | 71 |
| previous | 0.107 | 0.124 | 3.62 | 0.000 | 1.45 | 0.70 | 218/218 | — | 1 |
| incremental | 0.119 | 0.122 | 12.13 | 0.000 | 1.14 | 0.70 | 218/218 | — | 0 |
| vecto | 0.260 | 0.263 | 5.75 | 0.000 | 1.65 | 0.73 | 218/218 | — | 1 |
| vecto-main | 0.269 | 0.272 | 5.88 | 0.000 | 1.44 | 0.74 | 218/218 | — | 1 |
| hawk | 0.674 | 3.129 | 14.46 | 0.057 | 2.16 | 0.76 | 78/218 | — | 32 |
| qwen-cli | 0.876 | 3.361 | 22.75 | 0.000 | 1.49 | 0.97 | 218/218 | — | — |
| qwen-stock | 0.522 | 0.526 | 11.96 | 0.000 | 1.58 | 0.73 | 218/218 | — | 1 |
| split-marked | 1.009 | 3.488 | 21.25 | 0.000 | 2.15 | 0.79 | 218/218 | — | 0 |
| split | 0.742 | 3.218 | 15.38 | 0.000 | 1.77 | 0.66 | — | — | — |

### inspections

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 14.562 | 25.264 | 124.50 | 0.000 | 5.33 | 0.98 | 0/1 | — | 217 |
| previous | 0.862 | 2.455 | 12.04 | 0.000 | 2.93 | 0.91 | 1/1 | — | 5 |
| incremental | 0.871 | 2.453 | 12.58 | 0.000 | 2.94 | 0.91 | 1/1 | — | 5 |
| vecto | 15.262 | 20.150 | 137.58 | 0.000 | 5.36 | 0.99 | 0/1 | — | 217 |
| vecto-main | 15.947 | 20.133 | 145.04 | 0.000 | 5.34 | 1.01 | 0/1 | — | 217 |
| hawk | 14.821 | 19.762 | 136.46 | 0.241 | 5.47 | 0.98 | 0/1 | — | 217 |
| qwen-cli | 16.478 | 18.155 | 141.71 | 0.000 | 12.45 | 7.22 | 0/1 | — | — |
| qwen-stock | 14.896 | 22.532 | 128.75 | 0.000 | 5.24 | 0.98 | 0/1 | — | 217 |
| split-marked | 25.352 | 45.026 | 212.92 | 0.000 | 5.38 | 0.98 | 0/1 | — | 217 |
| split | 10.320 | 15.038 | 90.13 | 0.000 | 5.00 | 0.74 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
