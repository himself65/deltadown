# Incremental Marked benchmark

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 20 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

[Mixed Markdown and chunk-size analysis](../BENCHMARK.md#mixed-markdown) · [P5 vs P4](phase.md) · [Full-source controls](cross-project.md) · [Public READMEs](readmes.md) · [WebAgent adapter](webagent.md)

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the pre-optimization build](https://github.com/himself65/marked-incremental/commit/bc84fdff0a9c0bed57b880753447e4c622f13448). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

### Original workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.924 | 1.750 | 20.870 | 1.965 | 2.051 | 1.89× | 21.55× | 2.22× | 1.94× | 19/20 |
| table-500 | 29034 | 72 | 1.321 | 1.678 | 98.205 | 101.098 | 100.921 | 1.20× | 74.38× | 75.44× | 73.81× | 20/20 |
| table-random-200 | 12149 | 83 | 0.676 | 0.715 | 32.933 | 31.512 | 32.138 | 1.07× | 49.06× | 46.13× | 45.58× | 20/20 |
| plain-long | 11896 | 64 | 0.055 | 0.064 | 3.826 | 3.949 | 4.024 | 1.18× | 69.51× | 71.82× | 73.52× | 20/20 |
| rich-long | 5675 | 64 | 0.123 | 0.462 | 7.848 | 7.852 | 8.106 | 3.73× | 64.88× | 64.92× | 66.56× | 20/20 |
| fence-long | 11212 | 64 | 0.065 | 0.113 | 0.682 | 0.617 | 0.842 | 1.81× | 11.47× | 10.50× | 14.26× | 20/20 |
| late-defs | 5430 | 73 | 3.268 | 3.722 | 28.586 | 3.934 | 4.004 | 1.14× | 8.40× | 1.14× | 1.13× | 16/20 |
| short-paragraphs | 6943 | 52 | 0.109 | 0.105 | 5.226 | 0.342 | 0.354 | 0.98× | 48.45× | 3.26× | 3.35× | 20/20 |

### Additional rail workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| cue-review | 6355 | 79 | 0.409 | 0.444 | 7.243 | 7.261 | 7.580 | 1.09× | 17.61× | 17.86× | 18.26× | 20/20 |
| last-bus | 324 | 107 | 0.484 | 0.511 | 1.296 | 0.687 | 0.702 | 1.06× | 2.74× | 1.41× | 1.44× | 20/20 |
| transfer-guide | 2953 | 94 | 1.794 | 1.941 | 6.459 | 7.724 | 6.833 | 1.03× | 3.79× | 4.12× | 3.92× | 20/20 |
| departure-board | 14087 | 103 | 1.366 | 2.258 | 66.807 | 67.039 | 66.903 | 1.74× | 43.57× | 47.50× | 46.65× | 20/20 |
| dispatch-log | 8472 | 63 | 0.145 | 0.185 | 7.203 | 0.506 | 0.503 | 1.27× | 49.41× | 3.35× | 3.38× | 20/20 |
| display-preview | 8894 | 71 | 0.229 | 0.212 | 1.074 | 0.395 | 0.405 | 0.91× | 4.62× | 1.77× | 1.69× | 20/20 |
| inspections | 3755 | 217 | 1.713 | 1.427 | 18.786 | 20.178 | 22.033 | 0.84× | 11.66× | 13.06× | 13.58× | 20/20 |

## Full HTML through parse()

The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran 12 measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.

| Input | Verified prefixes | Stock ms | Previous ms | Current ms | vs stock | vs previous | Wins vs stock | Wins vs previous | Current p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 12.450 | 1.574 | 1.072 | 12.05× | 1.43× | 12/12 | 11/12 | 43.08 |
| table-500 | 72 | 141.558 | 6.527 | 6.313 | 21.93× | 1.04× | 12/12 | 7/12 | 170.17 |
| table-random-200 | 83 | 65.238 | 3.376 | 3.150 | 20.92× | 1.06× | 12/12 | 11/12 | 70.71 |
| plain-long | 64 | 7.427 | 0.544 | 0.559 | 13.72× | 1.02× | 12/12 | 6/12 | 25.08 |
| rich-long | 64 | 14.781 | 1.407 | 0.670 | 21.07× | 2.01× | 12/12 | 10/12 | 36.08 |
| fence-long | 64 | 2.031 | 0.710 | 0.714 | 2.96× | 1.06× | 12/12 | 7/12 | 33.46 |
| late-defs | 73 | 27.778 | 4.569 | 2.945 | 9.73× | 1.41× | 12/12 | 11/12 | 115.96 |
| short-paragraphs | 52 | 6.085 | 0.525 | 0.566 | 11.46× | 0.92× | 12/12 | 5/12 | 28.21 |
| cue-review | 79 | 16.534 | 1.575 | 1.552 | 10.65× | 0.96× | 12/12 | 5/12 | 47.17 |
| last-bus | 107 | 2.375 | 0.724 | 0.677 | 3.64× | 1.07× | 12/12 | 8/12 | 21.42 |
| transfer-guide | 94 | 14.898 | 4.632 | 3.472 | 4.21× | 1.28× | 12/12 | 11/12 | 146.25 |
| departure-board | 103 | 85.539 | 6.319 | 5.420 | 15.87× | 1.15× | 12/12 | 11/12 | 128.50 |
| dispatch-log | 63 | 15.865 | 0.684 | 0.610 | 17.17× | 1.08× | 12/12 | 9/12 | 16.75 |
| display-preview | 71 | 1.909 | 0.807 | 0.683 | 2.91× | 1.11× | 12/12 | 10/12 | 38.46 |
| inspections | 217 | 32.901 | 3.030 | 2.509 | 13.71× | 1.21× | 12/12 | 10/12 | 26.67 |

[Raw HTML timings](html.json) · [HTML metrics](html-summary.json)

## Prefix agreement and reuse

Full checks include the array metadata. Payload compares only array elements. Links compares the link dictionary. End compares the final payload after an explicit close where available. Raw split checks use a fresh splitter as their own reference.

| Arm | Full checks | Payload | Links | End payload | Full inputs | Lexer units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 1267 | 5223468 |
| previous | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 38 | 174576 |
| incremental | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 8 | 119844 |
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
| table-500 | — | 17723/17723 | — | 1 | 0 | 0 | 71 | 0 | 0 | 15 | 12 | 35 | 212 | 30838 | 31453 | 1059714 |
| table-random-200 | 83/83 | 8602/8602 | — | 0 | 0 | 0 | 80 | 0 | 0 | 17 | 4 | 32 | 247 | 14607 | 15175 | 537594 |
| plain-long | — | — | — | 0 | 0 | 0 | 0 | 63 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 386592 |
| rich-long | — | — | 12120/12126 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 184406 |
| fence-long | 63/63 | — | — | 0 | 0 | 0 | 0 | 62 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 364360 |
| late-defs | 2130/2132 | — | — | 0 | 2 | 2 | 0 | 1 | 0 | 152 | 24 | 113 | 4221 | 0 | 13896 | 208029 |
| short-paragraphs | 2526/2526 | — | — | 0 | 0 | 0 | 0 | 0 | 52 | 0 | 0 | 0 | 0 | 0 | 0 | 183964 |
| cue-review | — | — | 7364/7368 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 47 | 7001 | 0 | 7001 | 244965 |
| last-bus | 201/201 | — | 46/48 | 0 | 0 | 0 | 0 | 40 | 0 | 52 | 16 | 0 | 0 | 0 | 1870 | 16476 |
| transfer-guide | 2263/2271 | — | 0/73 | 2 | 12 | 10 | 0 | 0 | 0 | 43 | 0 | 130 | 10226 | 0 | 16691 | 142347 |
| departure-board | 102/102 | 13270/13270 | — | 0 | 0 | 0 | 102 | 0 | 0 | 20 | 2 | 32 | 279 | 16526 | 17230 | 745981 |
| dispatch-log | 1932/1932 | — | 0/1 | 0 | 0 | 0 | 0 | 17 | 44 | 0 | 0 | 0 | 0 | 0 | 0 | 252964 |
| display-preview | 218/218 | — | — | 0 | 0 | 0 | 0 | 68 | 0 | 0 | 1 | 0 | 0 | 0 | 4718 | 339909 |
| inspections | 1/1 | — | — | 5 | 0 | 0 | 0 | 122 | 0 | 132 | 95 | 0 | 0 | 0 | 11258 | 404545 |

## Eligible comparisons by document

Include a document only if all its complete tokens and links agree with stock Marked at every update and close. Each document contributes one paired wall-time median. A win means this library took less time. The local Qwen stock and Streamdown with Marked adapters are experiments with a shared engine. The raw splitter has no token output.

| Control | Eligible documents | Wins | Smallest speedup | Largest speedup |
| --- | ---: | ---: | ---: | ---: |
| full | 15/15 | 15/15 | 2.74× | 74.38× |
| previous | 15/15 | 12/15 | 0.84× | 3.73× |
| vecto | 15/15 | 15/15 | 1.14× | 75.44× |
| vecto-main | 15/15 | 15/15 | 1.13× | 73.81× |
| hawk | 0/15 | — | — | — |
| qwen-cli | 0/15 | — | — | — |
| qwen-stock | 1/15 | 1/1 | 3.70× | 3.70× |
| split-marked | 15/15 | 15/15 | 2.38× | 110.24× |

## Per-case results

Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.

### mixed-gfm

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 20.870 | 23.224 | 830.67 | 0.001 | 5.43 | 1.21 | 0/2032 | 0/223 | 61 |
| previous | 1.750 | 3.806 | 71.12 | 0.001 | 2.12 | 1.08 | 2032/2032 | 223/223 | 1 |
| incremental | 0.924 | 2.567 | 62.83 | 0.001 | 1.69 | 0.97 | 2032/2032 | 223/223 | 0 |
| vecto | 1.965 | 3.938 | 83.08 | 0.001 | 2.05 | 1.00 | 2024/2032 | 222/223 | 1 |
| vecto-main | 2.051 | 4.721 | 90.29 | 0.001 | 2.27 | 1.02 | 2024/2032 | 222/223 | 1 |
| hawk | 2.636 | 4.928 | 98.04 | 0.937 | 2.74 | 1.16 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 2.726 | 4.675 | 129.79 | 0.000 | 2.26 | 1.22 | 2030/2032 | 222/223 | — |
| qwen-stock | 2.079 | 3.978 | 77.46 | 0.000 | 2.08 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 4.518 | 6.243 | 192.42 | 0.000 | 3.06 | 1.07 | 2031/2032 | 222/223 | 0 |
| split | 2.167 | 4.043 | 75.00 | 0.000 | 1.70 | 0.75 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 98.205 | 122.502 | 2928.79 | 0.001 | 16.54 | 1.99 | — | 0/17723 | 72 |
| previous | 1.678 | 5.383 | 55.25 | 0.001 | 2.81 | 0.89 | — | 17723/17723 | 1 |
| incremental | 1.321 | 4.343 | 27.92 | 0.001 | 1.81 | 0.86 | — | 17723/17723 | 1 |
| vecto | 101.098 | 130.511 | 2873.42 | 0.001 | 16.61 | 2.01 | — | 0/17723 | 72 |
| vecto-main | 100.921 | 111.141 | 2904.92 | 0.001 | 16.30 | 2.01 | — | 0/17723 | 72 |
| hawk | 97.311 | 104.770 | 2876.17 | 5.323 | 16.28 | 2.00 | — | 0/17723 | 72 |
| qwen-cli | 135.229 | 177.994 | 4456.96 | 0.001 | 62.82 | 47.47 | — | 0/17723 | — |
| qwen-stock | 100.857 | 113.516 | 2953.29 | 0.001 | 16.52 | 2.00 | — | 0/17723 | 72 |
| split-marked | 126.073 | 137.053 | 3712.79 | 0.001 | 17.11 | 2.06 | — | 0/17723 | 72 |
| split | 28.666 | 39.130 | 831.62 | 0.000 | 4.61 | 0.51 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 32.933 | 43.245 | 745.83 | 0.000 | 9.23 | 1.46 | 0/83 | 0/8602 | 83 |
| previous | 0.715 | 1.970 | 31.58 | 0.000 | 2.48 | 0.99 | 83/83 | 8602/8602 | 1 |
| incremental | 0.676 | 0.863 | 29.17 | 0.000 | 2.02 | 0.98 | 83/83 | 8602/8602 | 0 |
| vecto | 31.512 | 38.504 | 786.50 | 0.001 | 9.27 | 1.48 | 83/83 | 200/8602 | 1 |
| vecto-main | 32.138 | 37.376 | 782.71 | 0.001 | 9.31 | 1.52 | 83/83 | 200/8602 | 1 |
| hawk | 31.007 | 35.864 | 759.79 | 1.268 | 9.44 | 1.47 | 0/83 | 0/8602 | 83 |
| qwen-cli | 40.507 | 54.791 | 1030.37 | 0.000 | 34.59 | 23.20 | 83/83 | 200/8602 | — |
| qwen-stock | 31.303 | 37.133 | 748.79 | 0.000 | 9.18 | 1.48 | 83/83 | 200/8602 | 1 |
| split-marked | 40.112 | 49.056 | 991.46 | 0.000 | 9.33 | 1.52 | 83/83 | 200/8602 | 0 |
| split | 9.877 | 14.831 | 235.96 | 0.000 | 4.93 | 0.72 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 3.826 | 6.912 | 110.63 | 0.000 | 1.52 | 0.70 | — | — | 64 |
| previous | 0.064 | 0.068 | 0.75 | 0.000 | 0.80 | 0.34 | — | — | 1 |
| incremental | 0.055 | 0.058 | 0.79 | 0.000 | 0.51 | 0.03 | — | — | 0 |
| vecto | 3.949 | 7.046 | 115.08 | 0.000 | 1.54 | 0.72 | — | — | 64 |
| vecto-main | 4.024 | 7.206 | 121.88 | 0.001 | 1.58 | 0.73 | — | — | 64 |
| hawk | 3.968 | 7.198 | 117.75 | 0.179 | 1.55 | 0.71 | — | — | 64 |
| qwen-cli | 1.090 | 4.251 | 31.58 | 0.000 | 0.48 | 0.02 | — | — | — |
| qwen-stock | 4.455 | 7.572 | 128.42 | 0.000 | 1.56 | 0.71 | — | — | 64 |
| split-marked | 6.143 | 9.230 | 177.54 | 0.000 | 2.08 | 0.76 | — | — | 64 |
| split | 2.419 | 5.527 | 68.62 | 0.000 | 1.82 | 0.64 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 7.848 | 10.235 | 233.42 | 0.000 | 4.98 | 0.92 | — | — | 64 |
| previous | 0.462 | 1.401 | 18.79 | 0.000 | 1.33 | 0.59 | — | — | 1 |
| incremental | 0.123 | 0.135 | 2.79 | 0.000 | 0.52 | 0.14 | — | — | 0 |
| vecto | 7.852 | 10.147 | 229.92 | 0.001 | 5.16 | 0.95 | — | — | 64 |
| vecto-main | 8.106 | 10.643 | 234.38 | 0.001 | 5.13 | 0.94 | — | — | 64 |
| hawk | 7.908 | 10.250 | 227.12 | 0.382 | 5.15 | 0.92 | — | — | 64 |
| qwen-cli | 8.492 | 11.403 | 240.96 | 0.000 | 6.18 | 3.33 | — | — | — |
| qwen-stock | 8.119 | 10.355 | 238.00 | 0.000 | 5.17 | 0.95 | — | — | 64 |
| split-marked | 9.127 | 11.476 | 280.63 | 0.000 | 5.15 | 0.96 | — | — | 64 |
| split | 1.382 | 3.707 | 39.62 | 0.000 | 1.43 | 0.63 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.682 | 2.803 | 26.79 | 0.000 | 1.00 | 0.43 | 0/63 | — | 64 |
| previous | 0.113 | 0.244 | 1.83 | 0.000 | 0.66 | 0.41 | 63/63 | — | 1 |
| incremental | 0.065 | 0.108 | 0.71 | 0.000 | 0.58 | 0.04 | 63/63 | — | 0 |
| vecto | 0.617 | 2.768 | 28.83 | 0.000 | 1.13 | 0.40 | 63/63 | — | 1 |
| vecto-main | 0.842 | 3.026 | 35.42 | 0.001 | 0.96 | 0.42 | 63/63 | — | 1 |
| hawk | 0.674 | 2.834 | 30.38 | 0.089 | 1.02 | 0.43 | 0/63 | — | 64 |
| qwen-cli | 2.422 | 4.740 | 85.58 | 0.000 | 1.02 | 0.76 | 63/63 | — | — |
| qwen-stock | 1.181 | 3.396 | 43.67 | 0.000 | 0.93 | 0.39 | 63/63 | — | 1 |
| split-marked | 2.875 | 4.878 | 94.75 | 0.000 | 2.04 | 0.69 | 63/63 | — | 0 |
| split | 2.057 | 4.229 | 76.71 | 0.000 | 1.33 | 0.37 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 28.586 | 38.564 | 715.13 | 0.000 | 5.46 | 1.20 | 0/2132 | — | 73 |
| previous | 3.722 | 7.517 | 93.12 | 0.001 | 4.29 | 1.16 | 2074/2132 | — | 3 |
| incremental | 3.268 | 6.580 | 143.13 | 0.000 | 3.38 | 1.23 | 2130/2132 | — | 0 |
| vecto | 3.934 | 8.560 | 97.21 | 0.001 | 4.23 | 1.12 | 2067/2132 | — | 3 |
| vecto-main | 4.004 | 7.268 | 96.71 | 0.001 | 4.96 | 1.17 | 2067/2132 | — | 3 |
| hawk | 4.368 | 7.034 | 126.50 | 1.400 | 4.72 | 1.21 | 1989/2132 | — | 2 |
| qwen-cli | 3.793 | 6.489 | 117.71 | 0.000 | 4.97 | 1.87 | 2072/2132 | — | — |
| qwen-stock | 4.083 | 7.108 | 97.33 | 0.000 | 5.02 | 1.26 | 2072/2132 | — | 3 |
| split-marked | 8.020 | 12.150 | 178.71 | 0.000 | 5.16 | 1.28 | 2072/2132 | — | 2 |
| split | 4.279 | 6.740 | 102.54 | 0.000 | 4.38 | 0.88 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 5.226 | 8.555 | 183.75 | 0.000 | 4.57 | 0.85 | 0/2526 | — | 52 |
| previous | 0.105 | 0.122 | 2.50 | 0.000 | 0.39 | 0.06 | 2526/2526 | — | 0 |
| incremental | 0.109 | 0.112 | 2.54 | 0.000 | 0.45 | 0.09 | 2526/2526 | — | 0 |
| vecto | 0.342 | 0.397 | 8.33 | 0.000 | 1.79 | 0.78 | 2526/2526 | — | 1 |
| vecto-main | 0.354 | 0.627 | 9.67 | 0.000 | 1.61 | 0.79 | 2526/2526 | — | 1 |
| hawk | 0.624 | 2.739 | 18.92 | 0.335 | 1.78 | 0.96 | 2425/2526 | — | 2 |
| qwen-cli | 0.905 | 3.158 | 24.38 | 0.000 | 1.53 | 0.86 | 2526/2526 | — | — |
| qwen-stock | 0.759 | 2.890 | 20.83 | 0.000 | 1.59 | 0.95 | 2526/2526 | — | 1 |
| split-marked | 1.833 | 4.015 | 53.38 | 0.000 | 2.57 | 0.87 | 2526/2526 | — | 0 |
| split | 1.152 | 3.306 | 35.67 | 0.000 | 1.46 | 0.65 | — | — | — |

### cue-review

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 7.243 | 8.880 | 162.29 | 0.000 | 6.10 | 1.54 | — | — | 79 |
| previous | 0.444 | 1.966 | 18.87 | 0.000 | 2.77 | 1.50 | — | — | 2 |
| incremental | 0.409 | 1.905 | 17.42 | 0.000 | 2.45 | 1.25 | — | — | 0 |
| vecto | 7.261 | 9.038 | 159.46 | 0.001 | 6.13 | 1.56 | — | — | 79 |
| vecto-main | 7.580 | 9.236 | 170.58 | 0.001 | 6.11 | 1.57 | — | — | 79 |
| hawk | 7.321 | 9.032 | 160.75 | 0.328 | 6.08 | 1.55 | — | — | 79 |
| qwen-cli | 7.739 | 9.931 | 166.12 | 0.000 | 6.52 | 3.18 | — | — | — |
| qwen-stock | 7.275 | 8.988 | 162.88 | 0.000 | 6.12 | 1.55 | — | — | 79 |
| split-marked | 8.722 | 10.338 | 190.67 | 0.000 | 6.10 | 1.60 | — | — | 79 |
| split | 1.449 | 3.053 | 36.54 | 0.000 | 2.12 | 0.67 | — | — | — |

### last-bus

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.296 | 2.962 | 23.58 | 0.000 | 4.26 | 1.84 | 0/201 | — | 107 |
| previous | 0.511 | 1.507 | 20.71 | 0.000 | 2.14 | 0.99 | 201/201 | — | 7 |
| incremental | 0.484 | 1.496 | 18.37 | 0.000 | 1.82 | 0.96 | 201/201 | — | 0 |
| vecto | 0.687 | 1.744 | 16.13 | 0.000 | 3.12 | 1.56 | 190/201 | — | 25 |
| vecto-main | 0.702 | 1.939 | 17.33 | 0.000 | 3.22 | 1.58 | 190/201 | — | 25 |
| hawk | 1.279 | 2.710 | 21.83 | 0.065 | 4.00 | 1.73 | 44/201 | — | 81 |
| qwen-cli | 0.708 | 1.724 | 13.92 | 0.000 | 3.13 | 1.71 | 197/201 | — | — |
| qwen-stock | 0.608 | 1.828 | 13.25 | 0.000 | 3.00 | 1.55 | 197/201 | — | 25 |
| split-marked | 1.189 | 2.496 | 24.25 | 0.000 | 3.90 | 1.64 | 198/201 | — | 24 |
| split | 0.612 | 1.785 | 13.42 | 0.000 | 2.79 | 1.33 | — | — | — |

### transfer-guide

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.459 | 11.517 | 173.37 | 0.000 | 5.17 | 0.93 | 0/2271 | — | 94 |
| previous | 1.941 | 4.433 | 128.29 | 0.000 | 3.40 | 0.91 | 1971/2271 | — | 12 |
| incremental | 1.794 | 4.803 | 94.79 | 0.000 | 2.77 | 0.94 | 2263/2271 | — | 2 |
| vecto | 7.724 | 11.595 | 163.17 | 0.001 | 5.15 | 0.92 | 0/2271 | — | 94 |
| vecto-main | 6.833 | 9.136 | 144.67 | 0.001 | 5.15 | 0.94 | 0/2271 | — | 94 |
| hawk | 1.035 | 2.532 | 19.54 | 0.242 | 2.55 | 0.92 | 2091/2271 | — | 4 |
| qwen-cli | 8.267 | 10.611 | 168.67 | 0.000 | 6.02 | 3.53 | 0/2271 | — | — |
| qwen-stock | 6.651 | 12.866 | 134.25 | 0.000 | 5.15 | 0.92 | 0/2271 | — | 94 |
| split-marked | 9.101 | 12.807 | 181.17 | 0.000 | 5.16 | 0.98 | 0/2271 | — | 94 |
| split | 2.624 | 5.418 | 50.33 | 0.000 | 4.95 | 0.72 | — | — | — |

### departure-board

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 66.807 | 78.511 | 1313.08 | 0.001 | 8.71 | 1.38 | 0/102 | 0/13270 | 103 |
| previous | 2.258 | 8.360 | 63.04 | 0.001 | 3.19 | 1.21 | 102/102 | 13270/13270 | 1 |
| incremental | 1.366 | 5.047 | 31.83 | 0.001 | 2.15 | 1.08 | 102/102 | 13270/13270 | 0 |
| vecto | 67.039 | 82.651 | 1287.21 | 0.001 | 8.68 | 1.39 | 0/102 | 0/13270 | 103 |
| vecto-main | 66.903 | 78.568 | 1360.67 | 0.001 | 8.66 | 1.40 | 0/102 | 0/13270 | 103 |
| hawk | 67.043 | 75.573 | 1334.42 | 2.215 | 8.30 | 1.24 | 0/102 | 0/13270 | 103 |
| qwen-cli | 91.592 | 120.522 | 1981.79 | 0.001 | 36.51 | 29.27 | 102/102 | 0/13270 | — |
| qwen-stock | 66.282 | 74.671 | 1380.00 | 0.001 | 8.68 | 1.39 | 102/102 | 0/13270 | 1 |
| split-marked | 81.901 | 92.082 | 1654.75 | 0.000 | 9.36 | 1.54 | 102/102 | 0/13270 | 0 |
| split | 20.244 | 28.282 | 378.29 | 0.000 | 4.55 | 0.62 | — | — | — |

### dispatch-log

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 7.203 | 14.062 | 243.17 | 0.000 | 3.94 | 0.84 | 0/1932 | — | 63 |
| previous | 0.185 | 0.277 | 11.00 | 0.000 | 1.37 | 0.67 | 1932/1932 | — | 1 |
| incremental | 0.145 | 0.228 | 5.08 | 0.000 | 0.39 | 0.09 | 1932/1932 | — | 0 |
| vecto | 0.506 | 0.955 | 19.92 | 0.000 | 1.57 | 0.77 | 1932/1932 | — | 3 |
| vecto-main | 0.503 | 0.771 | 18.92 | 0.000 | 1.70 | 0.78 | 1932/1932 | — | 3 |
| hawk | 0.980 | 2.549 | 30.71 | 0.394 | 1.80 | 0.96 | 1812/1932 | — | 5 |
| qwen-cli | 1.366 | 4.520 | 43.38 | 0.000 | 1.61 | 0.86 | 1932/1932 | — | — |
| qwen-stock | 1.187 | 3.975 | 33.50 | 0.000 | 1.61 | 0.95 | 1932/1932 | — | 3 |
| split-marked | 2.006 | 7.457 | 59.83 | 0.000 | 2.47 | 0.86 | 1932/1932 | — | 2 |
| split | 1.271 | 4.239 | 35.83 | 0.000 | 1.54 | 0.65 | — | — | — |

### display-preview

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.074 | 4.187 | 31.33 | 0.000 | 2.25 | 0.77 | 0/218 | — | 71 |
| previous | 0.212 | 0.452 | 15.38 | 0.000 | 1.49 | 0.70 | 218/218 | — | 1 |
| incremental | 0.229 | 0.682 | 5.96 | 0.000 | 0.67 | 0.45 | 218/218 | — | 0 |
| vecto | 0.395 | 0.888 | 13.58 | 0.000 | 1.42 | 0.73 | 218/218 | — | 1 |
| vecto-main | 0.405 | 0.903 | 14.42 | 0.000 | 1.50 | 0.74 | 218/218 | — | 1 |
| hawk | 0.997 | 4.237 | 32.46 | 0.078 | 2.19 | 0.78 | 78/218 | — | 32 |
| qwen-cli | 1.269 | 4.937 | 39.88 | 0.000 | 1.49 | 0.97 | 218/218 | — | — |
| qwen-stock | 0.758 | 3.132 | 28.12 | 0.000 | 1.59 | 0.74 | 218/218 | — | 1 |
| split-marked | 1.409 | 4.643 | 40.21 | 0.000 | 2.15 | 0.79 | 218/218 | — | 0 |
| split | 1.016 | 4.284 | 26.87 | 0.000 | 1.79 | 0.68 | — | — | — |

### inspections

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 18.786 | 37.670 | 192.83 | 0.000 | 5.36 | 0.98 | 0/1 | — | 217 |
| previous | 1.427 | 4.242 | 27.25 | 0.001 | 3.86 | 0.93 | 1/1 | — | 5 |
| incremental | 1.713 | 4.054 | 25.92 | 0.000 | 3.09 | 0.91 | 1/1 | — | 5 |
| vecto | 20.178 | 32.507 | 194.12 | 0.001 | 5.29 | 0.99 | 0/1 | — | 217 |
| vecto-main | 22.033 | 34.650 | 212.71 | 0.001 | 5.33 | 1.01 | 0/1 | — | 217 |
| hawk | 20.843 | 35.563 | 238.96 | 0.323 | 5.40 | 0.95 | 0/1 | — | 217 |
| qwen-cli | 22.459 | 25.450 | 235.58 | 0.000 | 12.38 | 7.22 | 0/1 | — | — |
| qwen-stock | 21.604 | 33.282 | 207.37 | 0.000 | 5.26 | 0.98 | 0/1 | — | 217 |
| split-marked | 34.609 | 63.046 | 346.75 | 0.000 | 5.38 | 0.99 | 0/1 | — | 217 |
| split | 13.454 | 20.325 | 149.29 | 0.000 | 5.00 | 0.74 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
