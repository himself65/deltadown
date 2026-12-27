# Incremental Marked benchmark

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 20 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

[Mixed Markdown and chunk-size analysis](../BENCHMARK.md#mixed-markdown)

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the pre-optimization build](https://github.com/himself65/marked-incremental/commit/bc84fdff0a9c0bed57b880753447e4c622f13448). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

### Original workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.507 | 0.766 | 8.796 | 0.892 | 0.883 | 1.40× | 16.71× | 1.67× | 1.66× | 20/20 |
| table-500 | 29034 | 72 | 1.459 | 1.332 | 86.722 | 83.210 | 81.733 | 0.90× | 57.59× | 57.71× | 56.62× | 20/20 |
| table-random-200 | 12149 | 83 | 1.257 | 1.090 | 47.234 | 46.106 | 46.625 | 0.82× | 38.93× | 38.71× | 37.58× | 20/20 |
| plain-long | 11896 | 64 | 0.078 | 0.100 | 5.932 | 6.167 | 6.170 | 1.33× | 74.50× | 76.38× | 76.19× | 20/20 |
| rich-long | 5675 | 64 | 0.125 | 0.493 | 8.737 | 8.668 | 8.927 | 3.80× | 69.15× | 70.03× | 72.46× | 20/20 |
| fence-long | 11212 | 64 | 0.141 | 0.110 | 0.761 | 0.715 | 1.006 | 0.82× | 5.22× | 4.60× | 6.89× | 20/20 |
| late-defs | 5430 | 73 | 2.890 | 3.290 | 24.700 | 3.150 | 3.268 | 1.14× | 8.54× | 1.07× | 1.13× | 15/20 |
| short-paragraphs | 6943 | 52 | 0.117 | 0.118 | 5.257 | 0.378 | 0.398 | 1.02× | 45.24× | 3.23× | 3.26× | 20/20 |

### Additional rail workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| cue-review | 6355 | 79 | 0.556 | 0.567 | 9.594 | 9.711 | 9.967 | 1.03× | 17.99× | 17.99× | 18.28× | 20/20 |
| last-bus | 324 | 107 | 0.902 | 0.842 | 2.356 | 1.160 | 1.158 | 0.96× | 2.59× | 1.27× | 1.27× | 19/20 |
| transfer-guide | 2953 | 94 | 2.260 | 2.799 | 8.980 | 9.963 | 9.895 | 1.21× | 3.97× | 4.51× | 3.98× | 20/20 |
| departure-board | 14087 | 103 | 2.153 | 1.836 | 58.360 | 59.332 | 58.505 | 0.84× | 27.08× | 26.62× | 26.73× | 20/20 |
| dispatch-log | 8472 | 63 | 0.127 | 0.157 | 6.264 | 0.405 | 0.422 | 1.22× | 47.74× | 3.17× | 3.27× | 20/20 |
| display-preview | 8894 | 71 | 0.274 | 0.205 | 1.227 | 0.436 | 0.399 | 0.79× | 4.40× | 1.57× | 1.47× | 20/20 |
| inspections | 3755 | 217 | 1.954 | 1.672 | 22.463 | 23.928 | 24.326 | 0.82× | 11.32× | 12.03× | 12.29× | 20/20 |

## Full HTML through parse()

The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran 12 measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.

| Input | Verified prefixes | Stock ms | Previous ms | Current ms | vs stock | vs previous | Wins vs stock | Wins vs previous | Current p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 6.180 | 0.637 | 0.532 | 11.99× | 1.15× | 12/12 | 9/12 | 16.62 |
| table-500 | 72 | 64.141 | 2.815 | 2.893 | 22.36× | 0.98× | 12/12 | 5/12 | 63.25 |
| table-random-200 | 83 | 31.415 | 1.482 | 1.518 | 20.95× | 0.98× | 12/12 | 3/12 | 27.37 |
| plain-long | 64 | 3.909 | 0.230 | 0.224 | 17.01× | 1.01× | 12/12 | 8/12 | 5.96 |
| rich-long | 64 | 7.293 | 0.502 | 0.275 | 25.96× | 1.86× | 12/12 | 12/12 | 6.46 |
| fence-long | 64 | 1.153 | 0.283 | 0.283 | 4.06× | 1.00× | 12/12 | 6/12 | 6.17 |
| late-defs | 73 | 12.759 | 1.757 | 1.319 | 9.77× | 1.30× | 12/12 | 11/12 | 27.58 |
| short-paragraphs | 52 | 3.460 | 0.242 | 0.235 | 15.03× | 1.02× | 12/12 | 7/12 | 7.04 |
| cue-review | 79 | 6.806 | 0.530 | 0.526 | 12.81× | 0.99× | 12/12 | 5/12 | 12.92 |
| last-bus | 107 | 0.830 | 0.327 | 0.274 | 3.04× | 1.19× | 12/12 | 12/12 | 11.96 |
| transfer-guide | 94 | 5.950 | 1.546 | 1.113 | 5.36× | 1.41× | 12/12 | 12/12 | 40.04 |
| departure-board | 103 | 39.670 | 2.538 | 2.535 | 15.66× | 1.02× | 12/12 | 8/12 | 39.50 |
| dispatch-log | 63 | 3.964 | 0.248 | 0.234 | 17.08× | 1.06× | 12/12 | 10/12 | 6.37 |
| display-preview | 71 | 0.876 | 0.272 | 0.255 | 3.48× | 1.07× | 12/12 | 11/12 | 5.42 |
| inspections | 217 | 14.640 | 1.192 | 1.085 | 13.38× | 1.11× | 12/12 | 12/12 | 11.12 |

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

For incremental, the numerator is the number of identical object references on consecutive writes. The denominator counts deeply equal reference blocks or rows at the same position. Inline identity is measured within changing paragraphs at the same array position. Spaces are excluded. Full inputs count writes that sent the entire raw or newline-normalized prefix to Marked. Lexer units include direct inline suffixes and table-cell calls, table recognition probes and block inputs for this library. Recoveries revisit document-wide references. Rebindings preserve the stable block structure during a recovery. Plain jobs count literal single-line inputs completed locally while Marked drains its inline queue. The local scanner can revisit text even when Marked input is zero. Wall and CPU times include those scans.

| Input | Blocks | Rows | Inline spans | Full inputs | Recoveries | Rebindings | Table updates | Literal updates | Plain groups | Plain jobs | Inline calls | Inline units | Table probe units | Lexer units | Full units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 2032/2032 | 223/223 | 98/112 | 0 | 0 | 0 | 2 | 0 | 0 | 49 | 0 | 0 | 0 | 1442 | 151622 |
| table-500 | — | 17723/17723 | — | 1 | 0 | 0 | 71 | 0 | 0 | 15 | 81 | 582 | 30838 | 31823 | 1059714 |
| table-random-200 | 83/83 | 8602/8602 | — | 0 | 0 | 0 | 80 | 0 | 0 | 17 | 78 | 617 | 14607 | 15545 | 537594 |
| plain-long | — | — | — | 0 | 0 | 0 | 0 | 63 | 0 | 0 | 0 | 0 | 0 | 0 | 386592 |
| rich-long | — | — | 12120/12126 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 184406 |
| fence-long | 63/63 | — | — | 0 | 0 | 0 | 0 | 62 | 0 | 1 | 0 | 0 | 0 | 11349 | 364360 |
| late-defs | 2130/2132 | — | — | 0 | 2 | 2 | 0 | 1 | 0 | 152 | 113 | 4221 | 0 | 13896 | 208029 |
| short-paragraphs | 2526/2526 | — | — | 0 | 0 | 0 | 0 | 0 | 52 | 0 | 0 | 0 | 0 | 0 | 183964 |
| cue-review | — | — | 7364/7368 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 52 | 8004 | 0 | 8004 | 244965 |
| last-bus | 201/201 | — | 46/48 | 0 | 0 | 0 | 0 | 40 | 0 | 52 | 0 | 0 | 0 | 1870 | 16476 |
| transfer-guide | 2263/2271 | — | 0/73 | 2 | 12 | 10 | 0 | 0 | 0 | 43 | 130 | 10226 | 0 | 16691 | 142347 |
| departure-board | 102/102 | 13270/13270 | — | 0 | 0 | 0 | 102 | 0 | 0 | 17 | 560 | 6071 | 16526 | 23022 | 745981 |
| dispatch-log | 1932/1932 | — | 0/1 | 0 | 0 | 0 | 0 | 17 | 44 | 0 | 0 | 0 | 0 | 0 | 252964 |
| display-preview | 218/218 | — | — | 0 | 0 | 0 | 0 | 68 | 0 | 1 | 0 | 0 | 0 | 9097 | 339909 |
| inspections | 1/1 | — | — | 5 | 0 | 0 | 0 | 122 | 0 | 132 | 0 | 0 | 0 | 11258 | 404545 |

## Eligible comparisons by document

Include a document only if all its complete tokens and links agree with stock Marked at every update and close. Each document contributes one paired wall-time median. A win means this library took less time. The local Qwen stock and Streamdown with Marked adapters are experiments with a shared engine. The raw splitter has no token output.

| Control | Eligible documents | Wins | Smallest speedup | Largest speedup |
| --- | ---: | ---: | ---: | ---: |
| full | 15/15 | 15/15 | 2.59× | 74.50× |
| previous | 15/15 | 8/15 | 0.79× | 3.80× |
| vecto | 15/15 | 15/15 | 1.07× | 76.38× |
| vecto-main | 15/15 | 15/15 | 1.13× | 76.19× |
| hawk | 0/15 | — | — | — |
| qwen-cli | 0/15 | — | — | — |
| qwen-stock | 1/15 | 1/1 | 3.76× | 3.76× |
| split-marked | 15/15 | 15/15 | 2.25× | 124.87× |

## Per-case results

Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.

### mixed-gfm

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 8.796 | 13.149 | 273.88 | 0.000 | 5.40 | 1.21 | 0/2032 | 0/223 | 61 |
| previous | 0.766 | 1.725 | 25.67 | 0.001 | 2.07 | 1.07 | 2032/2032 | 223/223 | 1 |
| incremental | 0.507 | 1.431 | 25.46 | 0.000 | 1.84 | 1.03 | 2032/2032 | 223/223 | 0 |
| vecto | 0.892 | 1.781 | 28.63 | 0.000 | 2.60 | 1.00 | 2024/2032 | 222/223 | 1 |
| vecto-main | 0.883 | 1.982 | 29.00 | 0.001 | 2.13 | 1.02 | 2024/2032 | 222/223 | 1 |
| hawk | 1.213 | 2.237 | 34.17 | 0.437 | 2.74 | 1.16 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 1.140 | 2.213 | 31.92 | 0.000 | 2.25 | 1.22 | 2030/2032 | 222/223 | — |
| qwen-stock | 0.889 | 1.852 | 23.00 | 0.000 | 2.21 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 1.905 | 3.035 | 47.88 | 0.000 | 3.06 | 1.07 | 2031/2032 | 222/223 | 0 |
| split | 1.069 | 1.994 | 27.79 | 0.000 | 1.70 | 0.75 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 86.722 | 110.159 | 2210.54 | 0.000 | 16.59 | 1.99 | — | 0/17723 | 72 |
| previous | 1.332 | 2.063 | 36.67 | 0.001 | 2.92 | 0.89 | — | 17723/17723 | 1 |
| incremental | 1.459 | 1.609 | 38.50 | 0.001 | 2.66 | 0.99 | — | 17723/17723 | 1 |
| vecto | 83.210 | 103.228 | 2196.21 | 0.001 | 16.26 | 2.01 | — | 0/17723 | 72 |
| vecto-main | 81.733 | 93.199 | 2154.83 | 0.001 | 16.07 | 1.85 | — | 0/17723 | 72 |
| hawk | 83.414 | 94.423 | 2180.21 | 4.208 | 16.60 | 2.00 | — | 0/17723 | 72 |
| qwen-cli | 113.412 | 154.863 | 3828.00 | 0.000 | 62.10 | 47.47 | — | 0/17723 | — |
| qwen-stock | 84.280 | 95.017 | 2194.75 | 0.000 | 15.89 | 2.00 | — | 0/17723 | 72 |
| split-marked | 109.307 | 121.667 | 2838.29 | 0.000 | 17.11 | 2.06 | — | 0/17723 | 72 |
| split | 24.240 | 33.085 | 625.92 | 0.000 | 4.62 | 0.51 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 47.234 | 54.727 | 1055.29 | 0.000 | 9.28 | 1.46 | 0/83 | 0/8602 | 83 |
| previous | 1.090 | 4.066 | 45.25 | 0.001 | 2.42 | 0.99 | 83/83 | 8602/8602 | 1 |
| incremental | 1.257 | 4.804 | 50.13 | 0.001 | 2.41 | 1.03 | 83/83 | 8602/8602 | 0 |
| vecto | 46.106 | 58.622 | 1044.71 | 0.001 | 9.35 | 1.47 | 83/83 | 200/8602 | 1 |
| vecto-main | 46.625 | 53.748 | 1046.33 | 0.001 | 9.24 | 1.48 | 83/83 | 200/8602 | 1 |
| hawk | 46.262 | 54.427 | 1032.87 | 1.887 | 9.22 | 1.47 | 0/83 | 0/8602 | 83 |
| qwen-cli | 58.402 | 74.992 | 1300.33 | 0.000 | 34.28 | 23.20 | 83/83 | 200/8602 | — |
| qwen-stock | 44.225 | 54.309 | 1059.33 | 0.000 | 9.26 | 1.48 | 83/83 | 200/8602 | 1 |
| split-marked | 56.905 | 64.883 | 1336.96 | 0.000 | 9.29 | 1.52 | 83/83 | 200/8602 | 0 |
| split | 13.694 | 19.929 | 310.50 | 0.000 | 4.95 | 0.71 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 5.932 | 10.050 | 184.00 | 0.000 | 1.52 | 0.70 | — | — | 64 |
| previous | 0.100 | 0.111 | 1.21 | 0.001 | 0.67 | 0.34 | — | — | 1 |
| incremental | 0.078 | 0.084 | 1.33 | 0.000 | 0.40 | 0.03 | — | — | 0 |
| vecto | 6.167 | 10.116 | 184.71 | 0.001 | 1.54 | 0.72 | — | — | 64 |
| vecto-main | 6.170 | 10.039 | 189.25 | 0.001 | 1.58 | 0.73 | — | — | 64 |
| hawk | 5.870 | 10.069 | 180.83 | 0.271 | 1.53 | 0.71 | — | — | 64 |
| qwen-cli | 1.632 | 5.528 | 49.71 | 0.000 | 0.48 | 0.02 | — | — | — |
| qwen-stock | 6.526 | 10.279 | 201.96 | 0.000 | 1.56 | 0.71 | — | — | 64 |
| split-marked | 10.251 | 13.932 | 297.71 | 0.000 | 2.08 | 0.76 | — | — | 64 |
| split | 3.685 | 7.489 | 110.46 | 0.000 | 1.82 | 0.64 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 8.737 | 11.396 | 269.29 | 0.000 | 5.15 | 0.92 | — | — | 64 |
| previous | 0.493 | 0.538 | 10.92 | 0.001 | 1.36 | 0.59 | — | — | 1 |
| incremental | 0.125 | 0.129 | 2.58 | 0.000 | 0.54 | 0.11 | — | — | 0 |
| vecto | 8.668 | 11.282 | 271.04 | 0.001 | 5.16 | 0.93 | — | — | 64 |
| vecto-main | 8.927 | 11.677 | 277.33 | 0.001 | 5.21 | 0.94 | — | — | 64 |
| hawk | 8.659 | 11.243 | 267.63 | 0.413 | 5.16 | 0.92 | — | — | 64 |
| qwen-cli | 9.186 | 12.001 | 281.13 | 0.000 | 6.22 | 3.35 | — | — | — |
| qwen-stock | 9.028 | 11.335 | 280.29 | 0.000 | 5.17 | 0.92 | — | — | 64 |
| split-marked | 10.664 | 13.081 | 315.25 | 0.000 | 5.19 | 0.96 | — | — | 64 |
| split | 1.506 | 3.925 | 45.33 | 0.000 | 1.43 | 0.63 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.761 | 2.955 | 20.08 | 0.000 | 1.00 | 0.43 | 0/63 | — | 64 |
| previous | 0.110 | 0.114 | 1.92 | 0.000 | 0.55 | 0.41 | 63/63 | — | 1 |
| incremental | 0.141 | 0.145 | 1.04 | 0.000 | 0.46 | 0.34 | 63/63 | — | 0 |
| vecto | 0.715 | 2.813 | 19.29 | 0.001 | 0.94 | 0.40 | 63/63 | — | 1 |
| vecto-main | 1.006 | 3.146 | 27.62 | 0.001 | 0.95 | 0.41 | 63/63 | — | 1 |
| hawk | 0.825 | 3.043 | 21.33 | 0.104 | 1.02 | 0.43 | 0/63 | — | 64 |
| qwen-cli | 2.653 | 4.869 | 73.63 | 0.000 | 1.02 | 0.76 | 63/63 | — | — |
| qwen-stock | 1.343 | 3.524 | 38.96 | 0.000 | 0.92 | 0.40 | 63/63 | — | 1 |
| split-marked | 3.069 | 5.245 | 85.42 | 0.000 | 2.03 | 0.68 | 63/63 | — | 0 |
| split | 2.366 | 4.585 | 66.67 | 0.000 | 1.31 | 0.36 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 24.700 | 33.208 | 553.50 | 0.000 | 5.45 | 1.20 | 0/2132 | — | 73 |
| previous | 3.290 | 6.159 | 55.42 | 0.001 | 4.54 | 1.24 | 2074/2132 | — | 3 |
| incremental | 2.890 | 6.186 | 84.46 | 0.000 | 3.36 | 1.22 | 2130/2132 | — | 0 |
| vecto | 3.150 | 6.739 | 52.75 | 0.001 | 4.23 | 1.12 | 2067/2132 | — | 3 |
| vecto-main | 3.268 | 5.985 | 57.29 | 0.001 | 4.61 | 1.17 | 2067/2132 | — | 3 |
| hawk | 3.242 | 5.982 | 73.21 | 1.188 | 4.58 | 1.17 | 1989/2132 | — | 2 |
| qwen-cli | 3.299 | 5.565 | 57.04 | 0.000 | 4.87 | 1.87 | 2072/2132 | — | — |
| qwen-stock | 3.194 | 5.691 | 58.58 | 0.000 | 4.69 | 1.18 | 2072/2132 | — | 3 |
| split-marked | 6.234 | 10.834 | 113.50 | 0.000 | 5.16 | 1.26 | 2072/2132 | — | 2 |
| split | 3.762 | 6.270 | 62.79 | 0.000 | 4.65 | 0.89 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 5.257 | 8.290 | 194.37 | 0.000 | 4.57 | 0.85 | 0/2526 | — | 52 |
| previous | 0.118 | 0.123 | 2.63 | 0.001 | 0.39 | 0.06 | 2526/2526 | — | 0 |
| incremental | 0.117 | 0.124 | 2.75 | 0.000 | 0.42 | 0.08 | 2526/2526 | — | 0 |
| vecto | 0.378 | 0.486 | 9.46 | 0.001 | 1.60 | 0.78 | 2526/2526 | — | 1 |
| vecto-main | 0.398 | 0.631 | 12.00 | 0.001 | 1.74 | 0.79 | 2526/2526 | — | 1 |
| hawk | 0.630 | 2.579 | 16.13 | 0.353 | 1.78 | 0.96 | 2425/2526 | — | 2 |
| qwen-cli | 0.976 | 3.075 | 24.63 | 0.000 | 1.53 | 0.86 | 2526/2526 | — | — |
| qwen-stock | 0.756 | 2.713 | 22.21 | 0.000 | 1.58 | 0.94 | 2526/2526 | — | 1 |
| split-marked | 1.956 | 3.941 | 57.00 | 0.000 | 2.57 | 0.88 | 2526/2526 | — | 0 |
| split | 1.170 | 3.285 | 37.63 | 0.000 | 1.46 | 0.65 | — | — | — |

### cue-review

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 9.594 | 11.974 | 220.54 | 0.000 | 6.10 | 1.54 | — | — | 79 |
| previous | 0.567 | 2.357 | 23.25 | 0.001 | 2.77 | 1.50 | — | — | 2 |
| incremental | 0.556 | 2.232 | 22.38 | 0.000 | 1.97 | 0.98 | — | — | 0 |
| vecto | 9.711 | 11.639 | 218.25 | 0.001 | 6.09 | 1.56 | — | — | 79 |
| vecto-main | 9.967 | 11.911 | 232.13 | 0.001 | 6.10 | 1.57 | — | — | 79 |
| hawk | 9.658 | 11.420 | 218.67 | 0.441 | 6.12 | 1.55 | — | — | 79 |
| qwen-cli | 10.108 | 12.406 | 227.12 | 0.000 | 6.52 | 3.18 | — | — | — |
| qwen-stock | 8.892 | 11.267 | 216.58 | 0.000 | 6.12 | 1.55 | — | — | 79 |
| split-marked | 11.263 | 12.940 | 264.37 | 0.000 | 6.10 | 1.60 | — | — | 79 |
| split | 1.859 | 3.771 | 47.21 | 0.000 | 2.12 | 0.67 | — | — | — |

### last-bus

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 2.356 | 4.874 | 43.75 | 0.000 | 4.27 | 1.84 | 0/201 | — | 107 |
| previous | 0.842 | 2.396 | 33.67 | 0.001 | 1.93 | 0.99 | 201/201 | — | 7 |
| incremental | 0.902 | 2.345 | 35.67 | 0.000 | 1.90 | 1.00 | 201/201 | — | 0 |
| vecto | 1.160 | 2.726 | 29.08 | 0.001 | 3.12 | 1.56 | 190/201 | — | 25 |
| vecto-main | 1.158 | 2.752 | 27.46 | 0.001 | 3.22 | 1.58 | 190/201 | — | 25 |
| hawk | 2.046 | 4.138 | 38.83 | 0.108 | 3.97 | 1.72 | 44/201 | — | 81 |
| qwen-cli | 1.177 | 2.688 | 26.42 | 0.000 | 3.13 | 1.71 | 197/201 | — | — |
| qwen-stock | 1.004 | 2.474 | 22.87 | 0.000 | 3.00 | 1.55 | 197/201 | — | 25 |
| split-marked | 1.968 | 3.770 | 41.79 | 0.000 | 3.90 | 1.62 | 198/201 | — | 24 |
| split | 1.030 | 2.619 | 22.13 | 0.000 | 2.79 | 1.33 | — | — | — |

### transfer-guide

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 8.980 | 14.091 | 209.04 | 0.000 | 5.13 | 0.90 | 0/2271 | — | 94 |
| previous | 2.799 | 5.288 | 191.67 | 0.001 | 3.18 | 0.91 | 1971/2271 | — | 12 |
| incremental | 2.260 | 5.299 | 121.17 | 0.001 | 2.79 | 0.94 | 2263/2271 | — | 2 |
| vecto | 9.963 | 15.457 | 244.67 | 0.001 | 5.15 | 0.92 | 0/2271 | — | 94 |
| vecto-main | 9.895 | 12.640 | 199.42 | 0.001 | 5.16 | 0.93 | 0/2271 | — | 94 |
| hawk | 1.272 | 2.970 | 24.46 | 0.302 | 2.55 | 0.91 | 2091/2271 | — | 4 |
| qwen-cli | 11.516 | 13.573 | 228.75 | 0.000 | 6.02 | 3.52 | 0/2271 | — | — |
| qwen-stock | 9.037 | 11.966 | 177.50 | 0.000 | 5.14 | 0.92 | 0/2271 | — | 94 |
| split-marked | 11.964 | 16.035 | 244.71 | 0.000 | 5.13 | 0.98 | 0/2271 | — | 94 |
| split | 3.395 | 6.705 | 62.33 | 0.000 | 4.95 | 0.72 | — | — | — |

### departure-board

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 58.360 | 75.630 | 1087.25 | 0.000 | 8.61 | 1.38 | 0/102 | 0/13270 | 103 |
| previous | 1.836 | 7.257 | 49.71 | 0.001 | 3.20 | 1.21 | 102/102 | 13270/13270 | 1 |
| incremental | 2.153 | 7.919 | 55.58 | 0.001 | 3.20 | 1.24 | 102/102 | 13270/13270 | 0 |
| vecto | 59.332 | 68.976 | 1100.12 | 0.001 | 8.64 | 1.39 | 0/102 | 0/13270 | 103 |
| vecto-main | 58.505 | 67.399 | 1073.33 | 0.001 | 8.69 | 1.40 | 0/102 | 0/13270 | 103 |
| hawk | 57.989 | 66.484 | 1084.92 | 1.884 | 9.00 | 1.37 | 0/102 | 0/13270 | 103 |
| qwen-cli | 80.986 | 105.290 | 1520.54 | 0.000 | 35.95 | 29.27 | 102/102 | 0/13270 | — |
| qwen-stock | 59.481 | 68.378 | 1102.79 | 0.000 | 8.64 | 1.39 | 102/102 | 0/13270 | 1 |
| split-marked | 73.236 | 86.881 | 1378.00 | 0.000 | 9.36 | 1.54 | 102/102 | 0/13270 | 0 |
| split | 17.763 | 25.294 | 321.50 | 0.000 | 4.54 | 0.62 | — | — | — |

### dispatch-log

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.264 | 10.993 | 197.96 | 0.000 | 3.93 | 0.84 | 0/1932 | — | 63 |
| previous | 0.157 | 0.161 | 5.50 | 0.000 | 1.28 | 0.66 | 1932/1932 | — | 1 |
| incremental | 0.127 | 0.132 | 4.38 | 0.000 | 0.39 | 0.08 | 1932/1932 | — | 0 |
| vecto | 0.405 | 0.412 | 13.62 | 0.000 | 1.70 | 0.77 | 1932/1932 | — | 3 |
| vecto-main | 0.422 | 0.441 | 14.46 | 0.001 | 1.50 | 0.78 | 1932/1932 | — | 3 |
| hawk | 0.818 | 0.900 | 20.92 | 0.301 | 1.80 | 0.96 | 1812/1932 | — | 5 |
| qwen-cli | 1.192 | 5.321 | 31.50 | 0.000 | 1.52 | 0.86 | 1932/1932 | — | — |
| qwen-stock | 1.051 | 1.765 | 27.00 | 0.000 | 1.66 | 0.95 | 1932/1932 | — | 3 |
| split-marked | 1.800 | 6.107 | 48.21 | 0.000 | 2.44 | 0.85 | 1932/1932 | — | 2 |
| split | 1.164 | 5.352 | 29.79 | 0.000 | 1.54 | 0.65 | — | — | — |

### display-preview

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.227 | 4.546 | 29.79 | 0.000 | 2.25 | 0.77 | 0/218 | — | 71 |
| previous | 0.205 | 0.220 | 6.33 | 0.000 | 1.47 | 0.70 | 218/218 | — | 1 |
| incremental | 0.274 | 0.302 | 6.58 | 0.000 | 1.14 | 0.70 | 218/218 | — | 0 |
| vecto | 0.436 | 0.445 | 9.25 | 0.000 | 1.71 | 0.73 | 218/218 | — | 1 |
| vecto-main | 0.399 | 0.452 | 9.50 | 0.001 | 1.72 | 0.74 | 218/218 | — | 1 |
| hawk | 1.129 | 4.386 | 25.87 | 0.092 | 2.19 | 0.78 | 78/218 | — | 32 |
| qwen-cli | 1.437 | 4.786 | 39.25 | 0.000 | 1.64 | 0.97 | 218/218 | — | — |
| qwen-stock | 0.780 | 2.062 | 19.37 | 0.000 | 1.62 | 0.73 | 218/218 | — | 1 |
| split-marked | 1.635 | 5.016 | 37.25 | 0.000 | 2.15 | 0.79 | 218/218 | — | 0 |
| split | 1.241 | 4.588 | 26.17 | 0.000 | 1.77 | 0.67 | — | — | — |

### inspections

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 22.463 | 40.949 | 191.08 | 0.000 | 5.41 | 0.97 | 0/1 | — | 217 |
| previous | 1.672 | 4.042 | 24.92 | 0.001 | 2.93 | 0.90 | 1/1 | — | 5 |
| incremental | 1.954 | 4.173 | 25.58 | 0.000 | 2.92 | 0.92 | 1/1 | — | 5 |
| vecto | 23.928 | 33.631 | 199.50 | 0.001 | 5.36 | 0.99 | 0/1 | — | 217 |
| vecto-main | 24.326 | 34.847 | 217.62 | 0.001 | 5.33 | 1.01 | 0/1 | — | 217 |
| hawk | 22.911 | 33.529 | 212.79 | 0.382 | 5.33 | 0.98 | 0/1 | — | 217 |
| qwen-cli | 25.051 | 27.493 | 217.88 | 0.000 | 12.35 | 7.22 | 0/1 | — | — |
| qwen-stock | 22.547 | 27.697 | 198.58 | 0.000 | 5.22 | 0.98 | 0/1 | — | 217 |
| split-marked | 37.987 | 63.609 | 327.33 | 0.000 | 5.33 | 0.99 | 0/1 | — | 217 |
| split | 15.783 | 24.201 | 138.62 | 0.000 | 5.00 | 0.74 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
