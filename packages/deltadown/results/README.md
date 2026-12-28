# Incremental Marked benchmark

[Streaming AI answers on five runtimes](streaming-engines.md) · [中文报告](streaming-engines.zh-CN.md) · [Raw paired samples](streaming-engines.json)

The tables below describe an earlier build. With the current library, Marked 18.1.2 uses the compatibility path. Use the pinned historical checkout to reproduce these tables.

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 20 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

[Mixed Markdown and chunk-size analysis](../BENCHMARK.md#mixed-markdown) · [P7 vs P6](phase.md) · [Full-source controls](cross-project.md) · [Public READMEs](readmes.md) · [19 additional packages](unseen.md) · [14 other documents](other-docs.md) · [Other output contracts](grammars.md) · [WebAgent adapter](webagent.md) · [MangoStudio](mango.md) · [Iris](iris.md) · [Retained heap](retained.md)

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the pre-optimization build](https://github.com/himself65/deltadown/commit/bc84fdff0a9c0bed57b880753447e4c622f13448). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

### Original workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.310 | 0.675 | 6.936 | 0.649 | 0.695 | 2.05× | 20.95× | 1.88× | 1.99× | 20/20 |
| table-500 | 29034 | 72 | 0.824 | 0.876 | 55.610 | 56.325 | 54.548 | 1.02× | 67.49× | 68.22× | 66.88× | 20/20 |
| table-random-200 | 12149 | 83 | 0.658 | 0.668 | 30.887 | 30.323 | 30.250 | 0.98× | 46.97× | 45.11× | 45.47× | 20/20 |
| plain-long | 11896 | 64 | 0.059 | 0.069 | 3.980 | 4.020 | 4.089 | 1.18× | 67.06× | 69.17× | 69.37× | 20/20 |
| rich-long | 5675 | 64 | 0.106 | 0.383 | 6.835 | 6.865 | 7.117 | 3.50× | 65.24× | 64.40× | 67.05× | 20/20 |
| fence-long | 11212 | 64 | 0.050 | 0.094 | 0.587 | 0.564 | 0.788 | 1.79× | 12.20× | 11.47× | 16.07× | 20/20 |
| late-defs | 5430 | 73 | 1.799 | 2.161 | 17.036 | 2.133 | 2.234 | 1.28× | 9.09× | 1.18× | 1.26× | 19/20 |
| short-paragraphs | 6943 | 52 | 0.077 | 0.076 | 3.715 | 0.241 | 0.241 | 0.94× | 48.52× | 3.08× | 3.28× | 20/20 |

### Additional rail workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| cue-review | 6355 | 79 | 0.348 | 0.368 | 6.296 | 6.393 | 6.516 | 1.06× | 18.13× | 18.31× | 18.68× | 20/20 |
| last-bus | 324 | 107 | 0.341 | 0.474 | 1.292 | 0.653 | 0.700 | 1.40× | 3.69× | 1.93× | 1.89× | 20/20 |
| transfer-guide | 2953 | 94 | 1.583 | 1.667 | 6.329 | 7.058 | 6.539 | 1.01× | 3.82× | 4.39× | 4.19× | 20/20 |
| departure-board | 14087 | 103 | 0.825 | 1.293 | 37.662 | 37.645 | 37.588 | 1.52× | 43.73× | 45.14× | 45.74× | 20/20 |
| dispatch-log | 8472 | 63 | 0.089 | 0.115 | 4.527 | 0.315 | 0.325 | 1.25× | 49.39× | 3.41× | 3.32× | 20/20 |
| display-preview | 8894 | 71 | 0.162 | 0.130 | 0.796 | 0.296 | 0.295 | 0.87× | 4.84× | 2.09× | 1.85× | 20/20 |
| inspections | 3755 | 217 | 1.173 | 1.178 | 15.460 | 16.272 | 16.657 | 0.94× | 13.05× | 13.71× | 14.34× | 20/20 |

## Full HTML through parse()

The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran 12 measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.

| Input | Verified prefixes | Stock ms | Previous ms | Current ms | vs stock | vs previous | Wins vs stock | Wins vs previous | Current p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 6.994 | 0.707 | 0.551 | 12.67× | 1.26× | 12/12 | 10/12 | 20.75 |
| table-500 | 72 | 64.537 | 2.929 | 2.818 | 23.22× | 1.05× | 12/12 | 9/12 | 62.92 |
| table-random-200 | 83 | 30.701 | 1.577 | 1.454 | 21.10× | 1.07× | 12/12 | 9/12 | 27.00 |
| plain-long | 64 | 3.667 | 0.223 | 0.229 | 16.23× | 0.99× | 12/12 | 3/12 | 5.88 |
| rich-long | 64 | 6.863 | 0.496 | 0.274 | 25.36× | 1.79× | 12/12 | 11/12 | 6.54 |
| fence-long | 64 | 1.144 | 0.291 | 0.267 | 4.37× | 1.09× | 12/12 | 12/12 | 6.12 |
| late-defs | 73 | 12.602 | 1.723 | 1.259 | 10.19× | 1.40× | 12/12 | 12/12 | 21.75 |
| short-paragraphs | 52 | 3.323 | 0.231 | 0.225 | 14.77× | 0.99× | 12/12 | 5/12 | 6.79 |
| cue-review | 79 | 6.513 | 0.511 | 0.512 | 12.85× | 1.00× | 12/12 | 6/12 | 12.33 |
| last-bus | 107 | 0.806 | 0.324 | 0.180 | 4.49× | 1.78× | 12/12 | 12/12 | 5.75 |
| transfer-guide | 94 | 5.774 | 1.540 | 1.128 | 5.09× | 1.36× | 12/12 | 11/12 | 43.13 |
| departure-board | 103 | 41.450 | 2.589 | 2.070 | 20.20× | 1.26× | 12/12 | 12/12 | 31.42 |
| dispatch-log | 63 | 4.185 | 0.249 | 0.255 | 16.13× | 0.97× | 12/12 | 4/12 | 8.25 |
| display-preview | 71 | 0.952 | 0.288 | 0.257 | 3.75× | 1.06× | 12/12 | 12/12 | 9.75 |
| inspections | 217 | 16.237 | 1.302 | 1.592 | 10.36× | 0.82× | 12/12 | 0/12 | 15.08 |

[Raw HTML timings](html.json) · [HTML metrics](html-summary.json)

## Prefix agreement and reuse

Full checks include the array metadata. Payload compares only array elements. Links compares the link dictionary. End compares the final payload after an explicit close where available. Raw split checks use a fresh splitter as their own reference.

| Arm | Full checks | Payload | Links | End payload | Full inputs | Lexer units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 1267 | 5223468 |
| previous | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 38 | 174576 |
| incremental | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 8 | 72385 |
| vecto | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 729 | 4272115 |
| vecto-main | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 729 | 4272115 |
| hawk | 0/1267 | 1201/1267 | 0/1267 | 15/15 | 874 | 4361118 |
| qwen-cli | 0/1267 | 1163/1267 | 0/1267 | 13/15 | — | — |
| qwen-stock | 96/1267 | 1165/1267 | 96/1267 | 14/15 | 627 | 4267084 |
| split-marked | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 618 | 4253297 |
| split | — | 1267/1267 raw | — | — | — | — |

For incremental, the numerator is the number of identical object references on consecutive writes. The denominator counts deeply equal reference blocks or rows at the same position. Inline identity is measured within changing paragraphs at the same array position. Spaces are excluded. Full inputs count writes that sent the entire raw or newline-normalized prefix to Marked. Lexer units include direct inline suffixes and table-cell calls, table recognition probes and block inputs for this library. Recoveries revisit document-wide references. Rebindings preserve the stable block structure during a recovery. Plain and formatted jobs count simple single-line inputs completed locally while Marked drains its inline queue. The local scanner can revisit text even when Marked input is zero. Wall and CPU times include those scans.

| Input | Blocks | Rows | Inline spans | Full inputs | Recoveries | Rebindings | Table updates | Literal updates | Plain groups | Plain jobs | Formatted jobs | Inline calls | Inline units | Table probe units | Lexer units | Full units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 2032/2032 | 223/223 | 98/112 | 0 | 0 | 0 | 2 | 0 | 0 | 32 | 0 | 0 | 0 | 0 | 552 | 151622 |
| table-500 | — | 17723/17723 | — | 1 | 0 | 0 | 71 | 0 | 0 | 15 | 12 | 36 | 213 | 0 | 616 | 1059714 |
| table-random-200 | 83/83 | 8602/8602 | — | 0 | 0 | 0 | 80 | 0 | 0 | 17 | 4 | 33 | 248 | 0 | 569 | 537594 |
| plain-long | — | — | — | 0 | 0 | 0 | 0 | 63 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 386592 |
| rich-long | — | — | 12120/12126 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 184406 |
| fence-long | 63/63 | — | — | 0 | 0 | 0 | 0 | 62 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 364360 |
| late-defs | 2130/2132 | — | — | 0 | 2 | 2 | 0 | 1 | 0 | 143 | 24 | 113 | 4221 | 0 | 12837 | 208029 |
| short-paragraphs | 2526/2526 | — | — | 0 | 0 | 0 | 0 | 0 | 52 | 0 | 0 | 0 | 0 | 0 | 0 | 183964 |
| cue-review | — | — | 7364/7368 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 47 | 7001 | 0 | 7001 | 244965 |
| last-bus | 201/201 | — | 46/48 | 0 | 0 | 0 | 0 | 40 | 0 | 27 | 8 | 0 | 0 | 0 | 913 | 16476 |
| transfer-guide | 2263/2271 | — | 0/73 | 2 | 12 | 10 | 0 | 0 | 0 | 43 | 0 | 130 | 10226 | 0 | 16691 | 142347 |
| departure-board | 102/102 | 13270/13270 | — | 0 | 0 | 0 | 102 | 0 | 0 | 20 | 2 | 32 | 279 | 16526 | 17230 | 745981 |
| dispatch-log | 1932/1932 | — | 0/1 | 0 | 0 | 0 | 0 | 17 | 44 | 0 | 0 | 0 | 0 | 0 | 0 | 252964 |
| display-preview | 218/218 | — | — | 0 | 0 | 0 | 0 | 68 | 0 | 0 | 1 | 0 | 0 | 0 | 4718 | 339909 |
| inspections | 1/1 | — | — | 5 | 0 | 0 | 0 | 122 | 0 | 132 | 95 | 0 | 0 | 0 | 11258 | 404545 |

## Eligible comparisons by document

Include a document only if all its complete tokens and links agree with stock Marked at every update and close. Each document contributes one paired wall-time median. A win means this library took less time. The local Qwen stock and Streamdown with Marked adapters are experiments with a shared engine. The raw splitter has no token output.

| Control | Eligible documents | Wins | Smallest speedup | Largest speedup |
| --- | ---: | ---: | ---: | ---: |
| full | 15/15 | 15/15 | 3.69× | 67.49× |
| previous | 15/15 | 11/15 | 0.87× | 3.50× |
| vecto | 15/15 | 15/15 | 1.18× | 69.17× |
| vecto-main | 15/15 | 15/15 | 1.26× | 69.37× |
| hawk | 0/15 | — | — | — |
| qwen-cli | 0/15 | — | — | — |
| qwen-stock | 1/15 | 1/1 | 3.72× | 3.72× |
| split-marked | 15/15 | 15/15 | 2.46× | 109.94× |

## Per-case results

Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.

### mixed-gfm

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.936 | 9.924 | 218.75 | 0.001 | 5.38 | 1.21 | 0/2032 | 0/223 | 61 |
| previous | 0.675 | 1.562 | 24.04 | 0.000 | 2.06 | 1.07 | 2032/2032 | 223/223 | 1 |
| incremental | 0.310 | 1.117 | 24.08 | 0.000 | 1.85 | 0.98 | 2032/2032 | 223/223 | 0 |
| vecto | 0.649 | 1.528 | 22.08 | 0.000 | 2.36 | 1.00 | 2024/2032 | 222/223 | 1 |
| vecto-main | 0.695 | 2.061 | 22.83 | 0.000 | 2.13 | 1.02 | 2024/2032 | 222/223 | 1 |
| hawk | 0.976 | 1.917 | 27.79 | 0.367 | 2.90 | 1.16 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 0.911 | 2.000 | 25.62 | 0.000 | 2.26 | 1.22 | 2030/2032 | 222/223 | — |
| qwen-stock | 0.723 | 1.542 | 19.46 | 0.000 | 2.08 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 1.561 | 2.537 | 37.83 | 0.000 | 3.06 | 1.07 | 2031/2032 | 222/223 | 0 |
| split | 0.854 | 1.692 | 21.63 | 0.000 | 1.70 | 0.75 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 55.610 | 66.429 | 1455.04 | 0.000 | 16.60 | 1.99 | — | 0/17723 | 72 |
| previous | 0.876 | 1.137 | 25.54 | 0.000 | 2.87 | 0.92 | — | 17723/17723 | 1 |
| incremental | 0.824 | 1.047 | 18.96 | 0.000 | 1.50 | 0.71 | — | 17723/17723 | 1 |
| vecto | 56.325 | 73.731 | 1461.33 | 0.001 | 15.82 | 2.01 | — | 0/17723 | 72 |
| vecto-main | 54.548 | 63.270 | 1454.00 | 0.001 | 16.62 | 2.02 | — | 0/17723 | 72 |
| hawk | 55.138 | 63.541 | 1492.37 | 2.926 | 15.90 | 2.00 | — | 0/17723 | 72 |
| qwen-cli | 76.409 | 107.965 | 2708.71 | 0.000 | 62.84 | 47.47 | — | 0/17723 | — |
| qwen-stock | 55.957 | 64.688 | 1495.04 | 0.000 | 16.61 | 2.00 | — | 0/17723 | 72 |
| split-marked | 71.209 | 80.523 | 1865.75 | 0.000 | 17.10 | 2.06 | — | 0/17723 | 72 |
| split | 16.357 | 23.846 | 409.54 | 0.000 | 4.65 | 0.51 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 30.887 | 39.129 | 664.42 | 0.000 | 9.24 | 1.46 | 0/83 | 0/8602 | 83 |
| previous | 0.668 | 0.996 | 26.46 | 0.000 | 2.54 | 1.00 | 83/83 | 8602/8602 | 1 |
| incremental | 0.658 | 1.257 | 38.58 | 0.000 | 2.43 | 0.96 | 83/83 | 8602/8602 | 0 |
| vecto | 30.323 | 35.706 | 661.67 | 0.001 | 9.23 | 1.47 | 83/83 | 200/8602 | 1 |
| vecto-main | 30.250 | 35.869 | 675.08 | 0.001 | 9.26 | 1.48 | 83/83 | 200/8602 | 1 |
| hawk | 30.176 | 35.573 | 665.33 | 1.242 | 9.30 | 1.47 | 0/83 | 0/8602 | 83 |
| qwen-cli | 38.888 | 51.856 | 831.12 | 0.000 | 34.55 | 23.20 | 83/83 | 200/8602 | — |
| qwen-stock | 30.009 | 35.612 | 677.29 | 0.000 | 9.23 | 1.48 | 83/83 | 200/8602 | 1 |
| split-marked | 39.580 | 45.703 | 872.67 | 0.000 | 9.18 | 1.52 | 83/83 | 200/8602 | 0 |
| split | 9.588 | 14.798 | 206.42 | 0.000 | 4.95 | 0.72 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 3.980 | 7.112 | 114.42 | 0.000 | 1.52 | 0.70 | — | — | 64 |
| previous | 0.069 | 0.077 | 0.75 | 0.000 | 0.53 | 0.34 | — | — | 1 |
| incremental | 0.059 | 0.070 | 0.83 | 0.000 | 0.17 | 0.24 | — | — | 0 |
| vecto | 4.020 | 7.160 | 117.13 | 0.000 | 1.54 | 0.72 | — | — | 64 |
| vecto-main | 4.089 | 7.252 | 116.79 | 0.000 | 1.58 | 0.73 | — | — | 64 |
| hawk | 4.029 | 7.193 | 115.50 | 0.185 | 1.53 | 0.71 | — | — | 64 |
| qwen-cli | 1.084 | 4.277 | 31.54 | 0.000 | 0.48 | 0.02 | — | — | — |
| qwen-stock | 4.455 | 7.615 | 129.25 | 0.000 | 1.56 | 0.71 | — | — | 64 |
| split-marked | 6.470 | 9.705 | 187.08 | 0.000 | 2.08 | 0.76 | — | — | 64 |
| split | 2.516 | 5.696 | 72.25 | 0.000 | 1.82 | 0.64 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.835 | 9.030 | 201.12 | 0.000 | 5.15 | 0.92 | — | — | 64 |
| previous | 0.383 | 0.554 | 9.54 | 0.000 | 1.36 | 0.59 | — | — | 1 |
| incremental | 0.106 | 0.115 | 2.42 | 0.000 | 0.52 | 0.14 | — | — | 0 |
| vecto | 6.865 | 8.974 | 198.87 | 0.000 | 5.16 | 0.93 | — | — | 64 |
| vecto-main | 7.117 | 9.372 | 211.54 | 0.000 | 5.23 | 0.95 | — | — | 64 |
| hawk | 6.887 | 9.052 | 199.83 | 0.332 | 5.16 | 0.92 | — | — | 64 |
| qwen-cli | 7.346 | 9.860 | 211.96 | 0.000 | 6.20 | 3.35 | — | — | — |
| qwen-stock | 7.037 | 9.091 | 206.21 | 0.000 | 5.17 | 0.92 | — | — | 64 |
| split-marked | 8.079 | 10.191 | 233.13 | 0.000 | 5.11 | 0.96 | — | — | 64 |
| split | 1.282 | 3.377 | 35.63 | 0.000 | 1.52 | 0.63 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.587 | 2.524 | 19.17 | 0.000 | 1.00 | 0.43 | 0/63 | — | 64 |
| previous | 0.094 | 0.154 | 0.79 | 0.000 | 0.57 | 0.41 | 63/63 | — | 1 |
| incremental | 0.050 | 0.095 | 0.92 | 0.000 | 0.38 | 0.05 | 63/63 | — | 0 |
| vecto | 0.564 | 2.430 | 19.17 | 0.000 | 0.94 | 0.40 | 63/63 | — | 1 |
| vecto-main | 0.788 | 2.772 | 30.67 | 0.000 | 0.95 | 0.41 | 63/63 | — | 1 |
| hawk | 0.674 | 2.759 | 24.87 | 0.080 | 1.02 | 0.43 | 0/63 | — | 64 |
| qwen-cli | 2.218 | 4.158 | 70.75 | 0.000 | 1.02 | 0.76 | 63/63 | — | — |
| qwen-stock | 1.090 | 3.078 | 33.21 | 0.000 | 0.92 | 0.40 | 63/63 | — | 1 |
| split-marked | 2.507 | 4.519 | 77.21 | 0.000 | 2.03 | 0.68 | 63/63 | — | 0 |
| split | 1.999 | 3.987 | 60.12 | 0.000 | 1.31 | 0.36 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 17.036 | 23.062 | 388.79 | 0.000 | 5.52 | 1.20 | 0/2132 | — | 73 |
| previous | 2.161 | 4.722 | 36.33 | 0.000 | 4.22 | 1.26 | 2074/2132 | — | 3 |
| incremental | 1.799 | 4.021 | 43.38 | 0.000 | 3.25 | 1.26 | 2130/2132 | — | 0 |
| vecto | 2.133 | 4.665 | 36.96 | 0.000 | 4.23 | 1.12 | 2067/2132 | — | 3 |
| vecto-main | 2.234 | 4.316 | 38.13 | 0.000 | 4.60 | 1.17 | 2067/2132 | — | 3 |
| hawk | 2.472 | 4.527 | 50.96 | 0.853 | 4.58 | 1.17 | 1989/2132 | — | 2 |
| qwen-cli | 2.263 | 3.854 | 36.79 | 0.000 | 4.86 | 1.87 | 2072/2132 | — | — |
| qwen-stock | 2.449 | 4.224 | 38.87 | 0.000 | 4.88 | 1.18 | 2072/2132 | — | 3 |
| split-marked | 4.600 | 6.895 | 72.29 | 0.000 | 5.16 | 1.28 | 2072/2132 | — | 2 |
| split | 2.576 | 4.662 | 42.21 | 0.000 | 4.47 | 0.89 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 3.715 | 5.952 | 157.88 | 0.000 | 4.57 | 0.85 | 0/2526 | — | 52 |
| previous | 0.076 | 0.085 | 1.71 | 0.000 | 0.59 | 0.06 | 2526/2526 | — | 0 |
| incremental | 0.077 | 0.082 | 2.12 | 0.000 | 0.55 | 0.09 | 2526/2526 | — | 0 |
| vecto | 0.241 | 0.263 | 7.71 | 0.000 | 1.69 | 0.78 | 2526/2526 | — | 1 |
| vecto-main | 0.241 | 0.260 | 7.50 | 0.000 | 1.77 | 0.79 | 2526/2526 | — | 1 |
| hawk | 0.397 | 1.919 | 10.54 | 0.233 | 1.78 | 0.96 | 2425/2526 | — | 2 |
| qwen-cli | 0.631 | 2.132 | 18.54 | 0.000 | 1.53 | 0.86 | 2526/2526 | — | — |
| qwen-stock | 0.518 | 1.995 | 14.83 | 0.000 | 1.59 | 0.94 | 2526/2526 | — | 1 |
| split-marked | 1.316 | 2.951 | 41.08 | 0.000 | 2.57 | 0.87 | 2526/2526 | — | 0 |
| split | 0.830 | 2.367 | 27.50 | 0.000 | 1.46 | 0.65 | — | — | — |

### cue-review

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.296 | 7.659 | 137.96 | 0.000 | 6.10 | 1.54 | — | — | 79 |
| previous | 0.368 | 1.698 | 15.54 | 0.000 | 2.77 | 1.50 | — | — | 2 |
| incremental | 0.348 | 1.598 | 15.08 | 0.000 | 2.44 | 1.26 | — | — | 0 |
| vecto | 6.393 | 7.893 | 140.75 | 0.000 | 6.13 | 1.56 | — | — | 79 |
| vecto-main | 6.516 | 7.948 | 142.96 | 0.000 | 6.10 | 1.57 | — | — | 79 |
| hawk | 6.320 | 7.727 | 138.46 | 0.294 | 6.12 | 1.55 | — | — | 79 |
| qwen-cli | 6.807 | 8.620 | 145.50 | 0.000 | 6.57 | 3.18 | — | — | — |
| qwen-stock | 6.436 | 7.834 | 141.42 | 0.000 | 6.13 | 1.55 | — | — | 79 |
| split-marked | 7.544 | 8.874 | 165.75 | 0.000 | 6.13 | 1.60 | — | — | 79 |
| split | 1.220 | 2.580 | 29.96 | 0.000 | 2.12 | 0.67 | — | — | — |

### last-bus

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.292 | 2.735 | 22.75 | 0.000 | 4.29 | 1.84 | 0/201 | — | 107 |
| previous | 0.474 | 1.510 | 19.54 | 0.000 | 2.00 | 0.99 | 201/201 | — | 7 |
| incremental | 0.341 | 1.336 | 11.71 | 0.000 | 1.45 | 0.88 | 201/201 | — | 0 |
| vecto | 0.653 | 1.704 | 16.08 | 0.000 | 3.12 | 1.56 | 190/201 | — | 25 |
| vecto-main | 0.700 | 1.823 | 16.83 | 0.000 | 3.22 | 1.58 | 190/201 | — | 25 |
| hawk | 1.242 | 2.677 | 21.08 | 0.062 | 3.99 | 1.72 | 44/201 | — | 81 |
| qwen-cli | 0.663 | 1.684 | 13.08 | 0.000 | 3.13 | 1.71 | 197/201 | — | — |
| qwen-stock | 0.586 | 1.794 | 12.75 | 0.000 | 3.00 | 1.55 | 197/201 | — | 25 |
| split-marked | 1.147 | 2.444 | 23.04 | 0.000 | 3.90 | 1.62 | 198/201 | — | 24 |
| split | 0.616 | 1.671 | 12.58 | 0.000 | 2.79 | 1.33 | — | — | — |

### transfer-guide

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.329 | 9.778 | 146.00 | 0.000 | 5.13 | 0.91 | 0/2271 | — | 94 |
| previous | 1.667 | 3.597 | 125.04 | 0.000 | 3.18 | 0.91 | 1971/2271 | — | 12 |
| incremental | 1.583 | 3.900 | 82.67 | 0.000 | 2.79 | 0.97 | 2263/2271 | — | 2 |
| vecto | 7.058 | 11.113 | 157.96 | 0.000 | 5.15 | 0.92 | 0/2271 | — | 94 |
| vecto-main | 6.539 | 9.012 | 130.75 | 0.000 | 5.16 | 0.93 | 0/2271 | — | 94 |
| hawk | 0.908 | 2.261 | 15.25 | 0.218 | 2.55 | 0.91 | 2091/2271 | — | 4 |
| qwen-cli | 7.425 | 9.315 | 148.08 | 0.000 | 5.96 | 3.54 | 0/2271 | — | — |
| qwen-stock | 5.903 | 10.026 | 117.79 | 0.000 | 5.14 | 0.91 | 0/2271 | — | 94 |
| split-marked | 8.223 | 13.202 | 175.79 | 0.000 | 5.15 | 0.98 | 0/2271 | — | 94 |
| split | 2.448 | 4.963 | 44.92 | 0.000 | 4.96 | 0.72 | — | — | — |

### departure-board

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 37.662 | 50.546 | 675.21 | 0.000 | 8.64 | 1.38 | 0/102 | 0/13270 | 103 |
| previous | 1.293 | 5.179 | 34.96 | 0.000 | 3.39 | 1.21 | 102/102 | 13270/13270 | 1 |
| incremental | 0.825 | 1.582 | 17.25 | 0.000 | 2.11 | 1.07 | 102/102 | 13270/13270 | 0 |
| vecto | 37.645 | 46.318 | 680.04 | 0.001 | 8.69 | 1.39 | 0/102 | 0/13270 | 103 |
| vecto-main | 37.588 | 44.166 | 661.87 | 0.001 | 8.68 | 1.40 | 0/102 | 0/13270 | 103 |
| hawk | 37.686 | 44.398 | 678.87 | 1.215 | 8.98 | 1.37 | 0/102 | 0/13270 | 103 |
| qwen-cli | 51.861 | 70.006 | 911.63 | 0.000 | 35.75 | 29.26 | 102/102 | 0/13270 | — |
| qwen-stock | 37.839 | 45.123 | 692.29 | 0.000 | 8.63 | 1.39 | 102/102 | 0/13270 | 1 |
| split-marked | 47.497 | 54.703 | 866.04 | 0.000 | 9.40 | 1.54 | 102/102 | 0/13270 | 0 |
| split | 11.573 | 17.373 | 206.04 | 0.000 | 4.55 | 0.62 | — | — | — |

### dispatch-log

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 4.527 | 8.742 | 143.92 | 0.000 | 3.93 | 0.84 | 0/1932 | — | 63 |
| previous | 0.115 | 0.120 | 7.46 | 0.000 | 1.36 | 0.66 | 1932/1932 | — | 1 |
| incremental | 0.089 | 0.097 | 3.13 | 0.000 | 0.51 | 0.10 | 1932/1932 | — | 0 |
| vecto | 0.315 | 0.400 | 11.71 | 0.000 | 1.61 | 0.77 | 1932/1932 | — | 3 |
| vecto-main | 0.325 | 0.844 | 12.17 | 0.000 | 1.51 | 0.78 | 1932/1932 | — | 3 |
| hawk | 0.628 | 1.083 | 17.63 | 0.232 | 1.80 | 0.96 | 1812/1932 | — | 5 |
| qwen-cli | 0.786 | 2.010 | 22.46 | 0.000 | 1.52 | 0.86 | 1932/1932 | — | — |
| qwen-stock | 0.738 | 1.853 | 20.58 | 0.000 | 1.68 | 0.95 | 1932/1932 | — | 3 |
| split-marked | 1.251 | 4.834 | 35.25 | 0.000 | 2.51 | 0.85 | 1932/1932 | — | 2 |
| split | 0.788 | 1.835 | 20.92 | 0.000 | 1.54 | 0.65 | — | — | — |

### display-preview

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.796 | 3.412 | 18.17 | 0.000 | 2.44 | 0.77 | 0/218 | — | 71 |
| previous | 0.130 | 0.156 | 5.75 | 0.000 | 1.48 | 0.70 | 218/218 | — | 1 |
| incremental | 0.162 | 0.189 | 4.67 | 0.000 | 0.94 | 0.46 | 218/218 | — | 0 |
| vecto | 0.296 | 0.412 | 11.83 | 0.000 | 1.50 | 0.73 | 218/218 | — | 1 |
| vecto-main | 0.295 | 0.367 | 6.29 | 0.000 | 1.59 | 0.74 | 218/218 | — | 1 |
| hawk | 0.754 | 3.466 | 20.42 | 0.065 | 2.19 | 0.78 | 78/218 | — | 32 |
| qwen-cli | 0.968 | 3.717 | 27.29 | 0.000 | 1.49 | 0.97 | 218/218 | — | — |
| qwen-stock | 0.575 | 0.611 | 15.63 | 0.000 | 1.58 | 0.73 | 218/218 | — | 1 |
| split-marked | 1.141 | 3.938 | 34.37 | 0.000 | 2.15 | 0.79 | 218/218 | — | 0 |
| split | 0.820 | 3.515 | 20.29 | 0.000 | 1.77 | 0.66 | — | — | — |

### inspections

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 15.460 | 30.437 | 132.71 | 0.000 | 5.15 | 0.97 | 0/1 | — | 217 |
| previous | 1.178 | 3.304 | 17.87 | 0.000 | 3.28 | 0.91 | 1/1 | — | 5 |
| incremental | 1.173 | 2.926 | 15.42 | 0.000 | 3.00 | 0.90 | 1/1 | — | 5 |
| vecto | 16.272 | 24.774 | 137.96 | 0.001 | 5.21 | 0.99 | 0/1 | — | 217 |
| vecto-main | 16.657 | 26.443 | 147.83 | 0.001 | 5.37 | 1.01 | 0/1 | — | 217 |
| hawk | 15.844 | 25.808 | 154.37 | 0.271 | 5.53 | 0.98 | 0/1 | — | 217 |
| qwen-cli | 16.918 | 18.707 | 146.00 | 0.000 | 12.36 | 7.22 | 0/1 | — | — |
| qwen-stock | 15.686 | 21.563 | 143.58 | 0.000 | 5.23 | 0.98 | 0/1 | — | 217 |
| split-marked | 27.155 | 47.304 | 231.42 | 0.000 | 5.33 | 0.99 | 0/1 | — | 217 |
| split | 11.141 | 18.051 | 98.00 | 0.000 | 5.08 | 0.74 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
