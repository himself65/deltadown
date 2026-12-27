# Incremental Marked benchmark

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 20 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

[Mixed Markdown and chunk-size analysis](../BENCHMARK.md#mixed-markdown)

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the pre-optimization build](https://github.com/himself65/marked-incremental/commit/bc84fdff0a9c0bed57b880753447e4c622f13448). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

### Original workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.305 | 0.540 | 6.519 | 0.538 | 0.582 | 1.74× | 20.68× | 1.79× | 1.84× | 20/20 |
| table-500 | 29034 | 72 | 1.335 | 1.391 | 88.135 | 86.883 | 87.784 | 1.01× | 61.30× | 61.85× | 63.96× | 20/20 |
| table-random-200 | 12149 | 83 | 0.695 | 0.680 | 31.307 | 30.339 | 29.912 | 0.96× | 44.42× | 43.60× | 43.78× | 20/20 |
| plain-long | 11896 | 64 | 0.059 | 0.069 | 4.170 | 4.189 | 4.124 | 1.17× | 70.45× | 70.09× | 72.48× | 20/20 |
| rich-long | 5675 | 64 | 0.111 | 0.404 | 7.522 | 7.574 | 7.738 | 3.52× | 65.56× | 66.45× | 68.29× | 20/20 |
| fence-long | 11212 | 64 | 0.071 | 0.069 | 0.536 | 0.503 | 0.708 | 0.98× | 7.75× | 7.30× | 10.16× | 20/20 |
| late-defs | 5430 | 73 | 1.340 | 1.719 | 14.858 | 1.794 | 1.987 | 1.32× | 10.73× | 1.34× | 1.40× | 20/20 |
| short-paragraphs | 6943 | 52 | 0.077 | 0.075 | 3.819 | 0.239 | 0.249 | 1.01× | 50.38× | 3.13× | 3.18× | 20/20 |

### Additional rail workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| cue-review | 6355 | 79 | 0.354 | 0.370 | 6.323 | 6.406 | 6.595 | 1.02× | 17.83× | 17.91× | 18.48× | 20/20 |
| last-bus | 324 | 107 | 0.424 | 0.451 | 1.160 | 0.620 | 0.621 | 1.07× | 2.85× | 1.46× | 1.55× | 20/20 |
| transfer-guide | 2953 | 94 | 1.171 | 1.592 | 6.341 | 6.649 | 6.724 | 1.36× | 5.35× | 5.66× | 5.75× | 20/20 |
| departure-board | 14087 | 103 | 1.248 | 1.174 | 40.470 | 40.192 | 40.471 | 0.97× | 32.75× | 33.11× | 32.33× | 20/20 |
| dispatch-log | 8472 | 63 | 0.096 | 0.125 | 4.899 | 0.338 | 0.335 | 1.27× | 50.79× | 3.51× | 3.44× | 20/20 |
| display-preview | 8894 | 71 | 0.200 | 0.181 | 1.010 | 0.397 | 0.415 | 0.82× | 5.13× | 2.00× | 2.06× | 20/20 |
| inspections | 3755 | 217 | 1.197 | 1.171 | 18.763 | 19.145 | 21.052 | 0.96× | 15.61× | 16.19× | 17.48× | 20/20 |

## Full HTML through parse()

The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran 12 measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.

| Input | Verified prefixes | Stock ms | Previous ms | Current ms | vs stock | vs previous | Wins vs stock | Wins vs previous | Current p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 10.774 | 1.162 | 0.908 | 11.99× | 1.25× | 12/12 | 11/12 | 33.50 |
| table-500 | 72 | 100.211 | 4.855 | 4.672 | 20.75× | 1.02× | 12/12 | 8/12 | 123.54 |
| table-random-200 | 83 | 37.939 | 1.838 | 1.925 | 20.20× | 1.01× | 12/12 | 6/12 | 36.33 |
| plain-long | 64 | 4.352 | 0.276 | 0.269 | 16.40× | 1.02× | 12/12 | 9/12 | 7.04 |
| rich-long | 64 | 8.638 | 0.619 | 0.344 | 25.07× | 1.81× | 12/12 | 12/12 | 7.92 |
| fence-long | 64 | 1.388 | 0.340 | 0.349 | 3.99× | 0.99× | 12/12 | 5/12 | 7.46 |
| late-defs | 73 | 15.313 | 2.107 | 1.615 | 9.40× | 1.30× | 12/12 | 11/12 | 31.71 |
| short-paragraphs | 52 | 3.800 | 0.264 | 0.257 | 14.88× | 1.02× | 12/12 | 7/12 | 7.96 |
| cue-review | 79 | 7.279 | 0.569 | 0.585 | 12.44× | 0.98× | 12/12 | 4/12 | 15.37 |
| last-bus | 107 | 0.918 | 0.357 | 0.325 | 2.86× | 1.11× | 12/12 | 12/12 | 14.21 |
| transfer-guide | 94 | 6.749 | 1.748 | 1.280 | 5.20× | 1.36× | 12/12 | 10/12 | 48.79 |
| departure-board | 103 | 47.210 | 2.945 | 2.932 | 16.42× | 0.98× | 12/12 | 5/12 | 48.88 |
| dispatch-log | 63 | 4.560 | 0.275 | 0.283 | 16.52× | 1.02× | 12/12 | 7/12 | 7.38 |
| display-preview | 71 | 1.012 | 0.293 | 0.291 | 3.52× | 1.01× | 12/12 | 7/12 | 6.33 |
| inspections | 217 | 16.588 | 1.305 | 1.327 | 12.54× | 0.98× | 12/12 | 4/12 | 14.54 |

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
| last-bus | 201/201 | — | 46/48 | 0 | 0 | 0 | 0 | 37 | 0 | 0 | 0 | 0 | 1870 | 16476 |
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
| full | 6.519 | 8.454 | 220.75 | 0.001 | 5.45 | 1.21 | 0/2032 | 0/223 | 61 |
| previous | 0.540 | 1.458 | 19.29 | 0.000 | 2.16 | 1.08 | 2032/2032 | 223/223 | 1 |
| incremental | 0.305 | 1.223 | 16.71 | 0.000 | 2.03 | 1.02 | 2032/2032 | 223/223 | 0 |
| vecto | 0.538 | 1.410 | 19.29 | 0.000 | 2.13 | 1.00 | 2024/2032 | 222/223 | 1 |
| vecto-main | 0.582 | 1.476 | 19.92 | 0.000 | 2.13 | 1.02 | 2024/2032 | 222/223 | 1 |
| hawk | 0.918 | 1.836 | 26.46 | 0.355 | 2.74 | 1.16 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 0.958 | 2.083 | 29.04 | 0.000 | 2.26 | 1.22 | 2030/2032 | 222/223 | — |
| qwen-stock | 0.715 | 1.634 | 20.38 | 0.000 | 2.09 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 1.493 | 2.389 | 38.50 | 0.000 | 3.06 | 1.07 | 2031/2032 | 222/223 | 0 |
| split | 0.863 | 1.736 | 24.92 | 0.000 | 1.70 | 0.75 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 88.135 | 91.853 | 2334.92 | 0.001 | 16.55 | 1.99 | — | 0/17723 | 72 |
| previous | 1.391 | 3.873 | 39.83 | 0.001 | 2.75 | 0.88 | — | 17723/17723 | 1 |
| incremental | 1.335 | 2.797 | 39.29 | 0.001 | 2.55 | 0.89 | — | 17723/17723 | 1 |
| vecto | 86.883 | 85.822 | 2442.08 | 0.001 | 16.59 | 2.01 | — | 0/17723 | 72 |
| vecto-main | 87.784 | 90.821 | 2383.54 | 0.001 | 16.57 | 2.02 | — | 0/17723 | 72 |
| hawk | 86.661 | 86.660 | 2330.33 | 3.749 | 16.32 | 2.00 | — | 0/17723 | 72 |
| qwen-cli | 133.646 | 154.993 | 5604.75 | 0.001 | 62.61 | 47.47 | — | 0/17723 | — |
| qwen-stock | 82.724 | 87.226 | 2589.71 | 0.001 | 16.60 | 2.00 | — | 0/17723 | 72 |
| split-marked | 111.707 | 113.922 | 3180.46 | 0.001 | 16.09 | 2.06 | — | 0/17723 | 72 |
| split | 25.683 | 32.496 | 683.96 | 0.001 | 4.64 | 0.51 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 31.307 | 37.105 | 717.96 | 0.001 | 9.23 | 1.46 | 0/83 | 0/8602 | 83 |
| previous | 0.680 | 1.503 | 23.38 | 0.000 | 2.56 | 0.99 | 83/83 | 8602/8602 | 1 |
| incremental | 0.695 | 1.447 | 22.58 | 0.000 | 2.39 | 0.98 | 83/83 | 8602/8602 | 0 |
| vecto | 30.339 | 35.363 | 700.58 | 0.001 | 9.23 | 1.47 | 83/83 | 200/8602 | 1 |
| vecto-main | 29.912 | 34.572 | 705.46 | 0.001 | 9.23 | 1.48 | 83/83 | 200/8602 | 1 |
| hawk | 31.578 | 36.583 | 710.17 | 1.333 | 9.30 | 1.47 | 0/83 | 0/8602 | 83 |
| qwen-cli | 43.811 | 59.671 | 948.92 | 0.000 | 33.30 | 23.20 | 83/83 | 200/8602 | — |
| qwen-stock | 31.181 | 35.753 | 714.75 | 0.001 | 9.36 | 1.48 | 83/83 | 200/8602 | 1 |
| split-marked | 41.756 | 46.780 | 951.75 | 0.000 | 9.43 | 1.52 | 83/83 | 200/8602 | 0 |
| split | 10.031 | 14.409 | 233.83 | 0.000 | 5.00 | 0.72 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 4.170 | 7.634 | 121.17 | 0.000 | 1.53 | 0.70 | — | — | 64 |
| previous | 0.069 | 0.075 | 0.88 | 0.000 | 0.65 | 0.34 | — | — | 1 |
| incremental | 0.059 | 0.063 | 0.92 | 0.000 | 0.33 | 0.02 | — | — | 0 |
| vecto | 4.189 | 7.607 | 121.62 | 0.000 | 1.54 | 0.72 | — | — | 64 |
| vecto-main | 4.124 | 7.601 | 119.71 | 0.000 | 1.58 | 0.73 | — | — | 64 |
| hawk | 4.153 | 7.696 | 123.42 | 0.187 | 1.54 | 0.71 | — | — | 64 |
| qwen-cli | 1.190 | 4.653 | 35.04 | 0.000 | 0.48 | 0.02 | — | — | — |
| qwen-stock | 4.784 | 8.246 | 139.21 | 0.000 | 1.56 | 0.71 | — | — | 64 |
| split-marked | 6.755 | 10.232 | 200.04 | 0.000 | 2.08 | 0.76 | — | — | 64 |
| split | 2.658 | 6.094 | 76.12 | 0.000 | 1.82 | 0.64 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 7.522 | 10.033 | 221.46 | 0.000 | 5.14 | 0.92 | — | — | 64 |
| previous | 0.404 | 0.463 | 10.08 | 0.000 | 1.46 | 0.59 | — | — | 1 |
| incremental | 0.111 | 0.121 | 2.46 | 0.000 | 0.50 | 0.12 | — | — | 0 |
| vecto | 7.574 | 9.854 | 223.58 | 0.001 | 5.16 | 0.93 | — | — | 64 |
| vecto-main | 7.738 | 10.136 | 224.21 | 0.001 | 5.22 | 0.94 | — | — | 64 |
| hawk | 7.783 | 9.924 | 228.37 | 0.364 | 5.16 | 0.92 | — | — | 64 |
| qwen-cli | 8.469 | 11.407 | 240.88 | 0.000 | 6.16 | 3.35 | — | — | — |
| qwen-stock | 7.777 | 9.751 | 232.04 | 0.000 | 5.29 | 0.92 | — | — | 64 |
| split-marked | 8.954 | 11.355 | 262.50 | 0.000 | 5.11 | 0.96 | — | — | 64 |
| split | 1.404 | 3.723 | 39.29 | 0.000 | 1.43 | 0.63 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.536 | 2.317 | 14.79 | 0.000 | 1.00 | 0.43 | 0/63 | — | 64 |
| previous | 0.069 | 0.071 | 0.63 | 0.000 | 0.55 | 0.41 | 63/63 | — | 1 |
| incremental | 0.071 | 0.072 | 0.67 | 0.000 | 0.49 | 0.37 | 63/63 | — | 0 |
| vecto | 0.503 | 2.280 | 13.92 | 0.000 | 0.94 | 0.40 | 63/63 | — | 1 |
| vecto-main | 0.708 | 2.503 | 20.04 | 0.000 | 0.95 | 0.41 | 63/63 | — | 1 |
| hawk | 0.571 | 2.377 | 15.04 | 0.075 | 1.02 | 0.43 | 0/63 | — | 64 |
| qwen-cli | 1.928 | 3.771 | 53.21 | 0.000 | 1.02 | 0.76 | 63/63 | — | — |
| qwen-stock | 0.992 | 2.783 | 28.29 | 0.000 | 0.92 | 0.40 | 63/63 | — | 1 |
| split-marked | 2.166 | 4.005 | 61.08 | 0.000 | 2.04 | 0.69 | 63/63 | — | 0 |
| split | 1.637 | 3.439 | 47.17 | 0.000 | 1.31 | 0.36 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 14.858 | 19.242 | 342.54 | 0.000 | 5.51 | 1.18 | 0/2132 | — | 73 |
| previous | 1.719 | 3.590 | 30.13 | 0.000 | 4.14 | 1.17 | 2074/2132 | — | 3 |
| incremental | 1.340 | 3.046 | 34.13 | 0.000 | 3.35 | 1.18 | 2130/2132 | — | 0 |
| vecto | 1.794 | 3.743 | 31.38 | 0.000 | 4.73 | 1.13 | 2067/2132 | — | 3 |
| vecto-main | 1.987 | 3.812 | 30.58 | 0.000 | 4.52 | 1.15 | 2067/2132 | — | 3 |
| hawk | 2.006 | 3.702 | 39.75 | 0.789 | 4.58 | 1.18 | 1989/2132 | — | 2 |
| qwen-cli | 2.364 | 4.302 | 45.38 | 0.000 | 5.46 | 1.84 | 2072/2132 | — | — |
| qwen-stock | 1.988 | 3.875 | 30.13 | 0.000 | 4.46 | 1.19 | 2072/2132 | — | 3 |
| split-marked | 4.134 | 7.578 | 66.92 | 0.000 | 5.20 | 1.26 | 2072/2132 | — | 2 |
| split | 2.664 | 5.359 | 45.54 | 0.000 | 4.30 | 0.86 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 3.819 | 5.951 | 137.62 | 0.000 | 4.55 | 0.85 | 0/2526 | — | 52 |
| previous | 0.075 | 0.077 | 1.75 | 0.000 | 0.82 | 0.06 | 2526/2526 | — | 0 |
| incremental | 0.077 | 0.080 | 2.04 | 0.000 | 0.45 | 0.07 | 2526/2526 | — | 0 |
| vecto | 0.239 | 0.256 | 8.46 | 0.000 | 1.49 | 0.78 | 2526/2526 | — | 1 |
| vecto-main | 0.249 | 0.261 | 5.92 | 0.000 | 1.51 | 0.80 | 2526/2526 | — | 1 |
| hawk | 0.406 | 1.782 | 11.12 | 0.235 | 1.82 | 0.96 | 2425/2526 | — | 2 |
| qwen-cli | 0.660 | 2.243 | 17.42 | 0.000 | 1.53 | 0.86 | 2526/2526 | — | — |
| qwen-stock | 0.541 | 2.083 | 17.92 | 0.000 | 1.85 | 0.94 | 2526/2526 | — | 1 |
| split-marked | 1.302 | 2.897 | 38.42 | 0.000 | 2.59 | 0.88 | 2526/2526 | — | 0 |
| split | 0.834 | 2.462 | 26.08 | 0.000 | 1.45 | 0.65 | — | — | — |

### cue-review

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.323 | 7.691 | 140.71 | 0.000 | 6.07 | 1.54 | — | — | 79 |
| previous | 0.370 | 1.694 | 15.96 | 0.000 | 2.77 | 1.50 | — | — | 2 |
| incremental | 0.354 | 1.671 | 14.08 | 0.000 | 1.97 | 0.98 | — | — | 0 |
| vecto | 6.406 | 7.936 | 142.79 | 0.000 | 6.13 | 1.56 | — | — | 79 |
| vecto-main | 6.595 | 8.051 | 146.08 | 0.000 | 6.10 | 1.57 | — | — | 79 |
| hawk | 6.409 | 7.852 | 143.29 | 0.294 | 6.12 | 1.55 | — | — | 79 |
| qwen-cli | 6.893 | 8.764 | 151.92 | 0.000 | 6.54 | 3.18 | — | — | — |
| qwen-stock | 6.545 | 8.006 | 146.67 | 0.000 | 6.12 | 1.55 | — | — | 79 |
| split-marked | 7.728 | 9.067 | 171.71 | 0.000 | 6.09 | 1.60 | — | — | 79 |
| split | 1.243 | 2.693 | 31.71 | 0.000 | 2.12 | 0.67 | — | — | — |

### last-bus

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.160 | 2.208 | 21.96 | 0.000 | 4.29 | 1.84 | 0/201 | — | 107 |
| previous | 0.451 | 1.523 | 18.79 | 0.000 | 1.93 | 0.99 | 201/201 | — | 7 |
| incremental | 0.424 | 1.476 | 18.54 | 0.000 | 1.90 | 0.99 | 201/201 | — | 0 |
| vecto | 0.620 | 1.631 | 15.17 | 0.000 | 3.12 | 1.56 | 190/201 | — | 25 |
| vecto-main | 0.621 | 1.656 | 15.54 | 0.000 | 3.22 | 1.58 | 190/201 | — | 25 |
| hawk | 1.119 | 2.179 | 20.83 | 0.065 | 3.99 | 1.72 | 44/201 | — | 81 |
| qwen-cli | 0.699 | 1.810 | 15.08 | 0.000 | 3.13 | 1.71 | 197/201 | — | — |
| qwen-stock | 0.570 | 1.781 | 12.92 | 0.000 | 3.00 | 1.55 | 197/201 | — | 25 |
| split-marked | 1.136 | 2.329 | 23.33 | 0.000 | 3.90 | 1.64 | 198/201 | — | 24 |
| split | 0.577 | 1.756 | 12.46 | 0.000 | 2.79 | 1.33 | — | — | — |

### transfer-guide

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.341 | 8.170 | 124.29 | 0.000 | 5.12 | 0.91 | 0/2271 | — | 94 |
| previous | 1.592 | 3.231 | 118.46 | 0.000 | 3.18 | 0.91 | 1971/2271 | — | 12 |
| incremental | 1.171 | 2.803 | 56.38 | 0.000 | 2.80 | 0.95 | 2263/2271 | — | 2 |
| vecto | 6.649 | 8.817 | 135.46 | 0.001 | 5.16 | 0.92 | 0/2271 | — | 94 |
| vecto-main | 6.724 | 8.558 | 133.54 | 0.001 | 5.16 | 0.93 | 0/2271 | — | 94 |
| hawk | 1.033 | 2.635 | 18.04 | 0.248 | 2.34 | 0.70 | 2091/2271 | — | 4 |
| qwen-cli | 8.318 | 10.476 | 171.21 | 0.000 | 6.00 | 3.52 | 0/2271 | — | — |
| qwen-stock | 6.441 | 8.150 | 131.33 | 0.000 | 5.15 | 0.91 | 0/2271 | — | 94 |
| split-marked | 9.162 | 11.724 | 186.92 | 0.000 | 5.12 | 0.98 | 0/2271 | — | 94 |
| split | 2.582 | 4.846 | 49.46 | 0.000 | 4.96 | 0.72 | — | — | — |

### departure-board

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 40.470 | 46.195 | 758.37 | 0.001 | 8.66 | 1.38 | 0/102 | 0/13270 | 103 |
| previous | 1.174 | 5.466 | 30.33 | 0.000 | 3.28 | 1.21 | 102/102 | 13270/13270 | 1 |
| incremental | 1.248 | 5.522 | 31.50 | 0.000 | 3.19 | 1.20 | 102/102 | 13270/13270 | 0 |
| vecto | 40.192 | 46.452 | 762.42 | 0.001 | 8.65 | 1.39 | 0/102 | 0/13270 | 103 |
| vecto-main | 40.471 | 46.311 | 735.50 | 0.001 | 8.66 | 1.40 | 0/102 | 0/13270 | 103 |
| hawk | 39.946 | 46.051 | 715.42 | 1.401 | 8.95 | 1.37 | 0/102 | 0/13270 | 103 |
| qwen-cli | 61.477 | 85.052 | 1084.50 | 0.000 | 49.16 | 29.26 | 102/102 | 0/13270 | — |
| qwen-stock | 41.499 | 47.513 | 778.54 | 0.000 | 8.65 | 1.39 | 102/102 | 0/13270 | 1 |
| split-marked | 53.162 | 58.988 | 963.79 | 0.000 | 9.37 | 1.54 | 102/102 | 0/13270 | 0 |
| split | 12.052 | 17.302 | 214.54 | 0.000 | 4.53 | 0.62 | — | — | — |

### dispatch-log

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 4.899 | 9.649 | 154.88 | 0.000 | 3.93 | 0.84 | 0/1932 | — | 63 |
| previous | 0.125 | 0.142 | 5.96 | 0.000 | 1.28 | 0.66 | 1932/1932 | — | 1 |
| incremental | 0.096 | 0.104 | 3.50 | 0.000 | 0.34 | 0.08 | 1932/1932 | — | 0 |
| vecto | 0.338 | 0.679 | 12.67 | 0.000 | 1.58 | 0.77 | 1932/1932 | — | 3 |
| vecto-main | 0.335 | 0.595 | 11.96 | 0.000 | 1.65 | 0.78 | 1932/1932 | — | 3 |
| hawk | 0.692 | 1.526 | 20.58 | 0.264 | 1.80 | 0.96 | 1812/1932 | — | 5 |
| qwen-cli | 0.958 | 3.605 | 27.83 | 0.000 | 1.52 | 0.86 | 1932/1932 | — | — |
| qwen-stock | 0.784 | 1.742 | 23.71 | 0.000 | 1.77 | 0.95 | 1932/1932 | — | 3 |
| split-marked | 1.406 | 5.379 | 40.71 | 0.000 | 2.44 | 0.85 | 1932/1932 | — | 2 |
| split | 0.851 | 1.643 | 22.67 | 0.000 | 1.54 | 0.65 | — | — | — |

### display-preview

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.010 | 4.477 | 25.54 | 0.000 | 2.53 | 0.77 | 0/218 | — | 71 |
| previous | 0.181 | 0.235 | 9.58 | 0.000 | 1.20 | 0.70 | 218/218 | — | 1 |
| incremental | 0.200 | 0.235 | 21.04 | 0.000 | 1.14 | 0.70 | 218/218 | — | 0 |
| vecto | 0.397 | 0.673 | 13.54 | 0.000 | 1.59 | 0.73 | 218/218 | — | 1 |
| vecto-main | 0.415 | 0.750 | 13.46 | 0.000 | 1.63 | 0.74 | 218/218 | — | 1 |
| hawk | 1.032 | 4.293 | 31.08 | 0.086 | 2.19 | 0.78 | 78/218 | — | 32 |
| qwen-cli | 1.357 | 4.596 | 40.29 | 0.000 | 1.49 | 0.97 | 218/218 | — | — |
| qwen-stock | 0.798 | 1.935 | 20.33 | 0.000 | 1.58 | 0.73 | 218/218 | — | 1 |
| split-marked | 1.542 | 4.841 | 45.58 | 0.000 | 2.15 | 0.79 | 218/218 | — | 0 |
| split | 1.134 | 4.397 | 26.42 | 0.000 | 1.77 | 0.67 | — | — | — |

### inspections

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 18.763 | 33.061 | 158.58 | 0.000 | 5.30 | 0.98 | 0/1 | — | 217 |
| previous | 1.171 | 3.387 | 16.46 | 0.000 | 3.29 | 0.93 | 1/1 | — | 5 |
| incremental | 1.197 | 3.579 | 16.96 | 0.000 | 3.21 | 0.94 | 1/1 | — | 5 |
| vecto | 19.145 | 26.367 | 165.12 | 0.001 | 5.33 | 0.99 | 0/1 | — | 217 |
| vecto-main | 21.052 | 25.904 | 186.00 | 0.001 | 5.29 | 1.01 | 0/1 | — | 217 |
| hawk | 20.905 | 23.429 | 184.46 | 0.329 | 5.29 | 0.99 | 0/1 | — | 217 |
| qwen-cli | 21.359 | 23.312 | 185.46 | 0.001 | 12.48 | 7.22 | 0/1 | — | — |
| qwen-stock | 19.303 | 24.794 | 165.92 | 0.001 | 5.25 | 0.98 | 0/1 | — | 217 |
| split-marked | 31.420 | 53.709 | 276.46 | 0.000 | 5.33 | 0.99 | 0/1 | — | 217 |
| split | 12.531 | 19.380 | 118.54 | 0.000 | 4.99 | 0.72 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
