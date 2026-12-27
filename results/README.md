# Incremental Marked benchmark

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 20 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

[Mixed Markdown and chunk-size analysis](../BENCHMARK.md#mixed-markdown) · [P6 vs P5](phase.md) · [Full-source controls](cross-project.md) · [Public READMEs](readmes.md) · [19 additional packages](unseen.md) · [WebAgent adapter](webagent.md) · [MangoStudio](mango.md) · [Iris](iris.md) · [Retained heap](retained.md)

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the pre-optimization build](https://github.com/himself65/marked-incremental/commit/bc84fdff0a9c0bed57b880753447e4c622f13448). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

### Original workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.282 | 0.578 | 6.842 | 0.632 | 0.670 | 1.85× | 23.09× | 2.05× | 2.11× | 20/20 |
| table-500 | 29034 | 72 | 0.866 | 0.929 | 60.827 | 58.580 | 59.382 | 1.06× | 70.40× | 68.18× | 68.54× | 20/20 |
| table-random-200 | 12149 | 83 | 0.609 | 0.617 | 29.903 | 28.682 | 29.785 | 0.99× | 48.27× | 46.03× | 47.17× | 20/20 |
| plain-long | 11896 | 64 | 0.051 | 0.058 | 3.865 | 3.934 | 3.947 | 1.13× | 75.32× | 77.27× | 76.64× | 20/20 |
| rich-long | 5675 | 64 | 0.103 | 0.373 | 7.103 | 7.114 | 7.407 | 3.64× | 68.21× | 68.30× | 70.00× | 20/20 |
| fence-long | 11212 | 64 | 0.038 | 0.070 | 0.518 | 0.503 | 0.694 | 1.92× | 13.84× | 13.33× | 18.73× | 20/20 |
| late-defs | 5430 | 73 | 1.852 | 2.148 | 17.323 | 2.074 | 2.259 | 1.16× | 9.65× | 1.14× | 1.20× | 18/20 |
| short-paragraphs | 6943 | 52 | 0.072 | 0.070 | 3.815 | 0.245 | 0.240 | 0.98× | 52.40× | 3.32× | 3.31× | 20/20 |

### Additional rail workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| cue-review | 6355 | 79 | 0.338 | 0.357 | 6.253 | 6.369 | 6.518 | 1.06× | 18.37× | 18.76× | 19.35× | 20/20 |
| last-bus | 324 | 107 | 0.437 | 0.461 | 1.222 | 0.704 | 0.707 | 1.06× | 2.81× | 1.58× | 1.61× | 20/20 |
| transfer-guide | 2953 | 94 | 1.588 | 1.749 | 6.021 | 7.158 | 6.374 | 1.11× | 3.84× | 4.37× | 4.00× | 20/20 |
| departure-board | 14087 | 103 | 0.800 | 1.250 | 37.794 | 38.713 | 38.940 | 1.55× | 45.76× | 46.38× | 44.55× | 20/20 |
| dispatch-log | 8472 | 63 | 0.114 | 0.138 | 5.140 | 0.369 | 0.386 | 1.28× | 46.01× | 3.25× | 3.30× | 20/20 |
| display-preview | 8894 | 71 | 0.197 | 0.186 | 0.962 | 0.348 | 0.376 | 0.92× | 4.85× | 1.73× | 1.84× | 20/20 |
| inspections | 3755 | 217 | 1.141 | 1.209 | 16.099 | 16.795 | 17.730 | 1.02× | 13.78× | 14.40× | 14.98× | 20/20 |

## Full HTML through parse()

The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran 12 measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.

| Input | Verified prefixes | Stock ms | Previous ms | Current ms | vs stock | vs previous | Wins vs stock | Wins vs previous | Current p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 5.898 | 0.628 | 0.443 | 13.43× | 1.44× | 12/12 | 12/12 | 13.13 |
| table-500 | 72 | 59.548 | 2.816 | 2.688 | 22.59× | 1.03× | 12/12 | 9/12 | 59.46 |
| table-random-200 | 83 | 29.945 | 1.448 | 1.401 | 21.53× | 1.03× | 12/12 | 9/12 | 26.29 |
| plain-long | 64 | 3.676 | 0.229 | 0.229 | 16.08× | 1.00× | 12/12 | 7/12 | 5.92 |
| rich-long | 64 | 6.859 | 0.484 | 0.271 | 25.47× | 1.82× | 12/12 | 12/12 | 6.46 |
| fence-long | 64 | 1.156 | 0.290 | 0.271 | 4.33× | 1.08× | 12/12 | 11/12 | 6.21 |
| late-defs | 73 | 13.491 | 1.835 | 1.365 | 10.05× | 1.36× | 12/12 | 12/12 | 25.21 |
| short-paragraphs | 52 | 3.443 | 0.263 | 0.251 | 13.50× | 1.00× | 12/12 | 6/12 | 7.21 |
| cue-review | 79 | 7.194 | 0.580 | 0.588 | 12.26× | 1.03× | 12/12 | 9/12 | 16.00 |
| last-bus | 107 | 0.936 | 0.363 | 0.315 | 3.22× | 1.28× | 12/12 | 11/12 | 11.87 |
| transfer-guide | 94 | 6.711 | 1.731 | 1.246 | 5.29× | 1.40× | 12/12 | 12/12 | 49.96 |
| departure-board | 103 | 40.577 | 2.551 | 2.029 | 20.07× | 1.27× | 12/12 | 12/12 | 30.96 |
| dispatch-log | 63 | 3.950 | 0.259 | 0.244 | 16.11× | 1.05× | 12/12 | 10/12 | 6.54 |
| display-preview | 71 | 0.869 | 0.276 | 0.253 | 3.52× | 1.08× | 12/12 | 11/12 | 5.50 |
| inspections | 217 | 14.712 | 1.234 | 1.492 | 9.84× | 0.83× | 12/12 | 1/12 | 13.62 |

[Raw HTML timings](html.json) · [HTML metrics](html-summary.json)

## Prefix agreement and reuse

Full checks include the array metadata. Payload compares only array elements. Links compares the link dictionary. End compares the final payload after an explicit close where available. Raw split checks use a fresh splitter as their own reference.

| Arm | Full checks | Payload | Links | End payload | Full inputs | Lexer units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 1267 | 5223468 |
| previous | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 38 | 174576 |
| incremental | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 8 | 74401 |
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
| full | 15/15 | 15/15 | 2.81× | 75.32× |
| previous | 15/15 | 12/15 | 0.92× | 3.64× |
| vecto | 15/15 | 15/15 | 1.14× | 77.27× |
| vecto-main | 15/15 | 15/15 | 1.20× | 76.64× |
| hawk | 0/15 | — | — | — |
| qwen-cli | 0/15 | — | — | — |
| qwen-stock | 1/15 | 1/1 | 3.76× | 3.76× |
| split-marked | 15/15 | 15/15 | 2.44× | 122.20× |

## Per-case results

Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.

### mixed-gfm

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.842 | 9.697 | 208.00 | 0.000 | 5.43 | 1.21 | 0/2032 | 0/223 | 61 |
| previous | 0.578 | 1.437 | 17.71 | 0.000 | 2.00 | 1.07 | 2032/2032 | 223/223 | 1 |
| incremental | 0.282 | 1.060 | 18.12 | 0.000 | 1.76 | 0.95 | 2032/2032 | 223/223 | 0 |
| vecto | 0.632 | 1.425 | 20.42 | 0.000 | 2.21 | 1.00 | 2024/2032 | 222/223 | 1 |
| vecto-main | 0.670 | 1.794 | 20.92 | 0.000 | 2.13 | 1.02 | 2024/2032 | 222/223 | 1 |
| hawk | 0.930 | 1.831 | 24.25 | 0.347 | 2.74 | 1.16 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 0.851 | 1.748 | 23.00 | 0.000 | 2.26 | 1.22 | 2030/2032 | 222/223 | — |
| qwen-stock | 0.695 | 1.514 | 16.71 | 0.000 | 2.08 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 1.491 | 2.455 | 36.58 | 0.000 | 3.06 | 1.07 | 2031/2032 | 222/223 | 0 |
| split | 0.829 | 1.637 | 21.17 | 0.000 | 1.70 | 0.75 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 60.827 | 76.616 | 1596.46 | 0.000 | 16.54 | 1.99 | — | 0/17723 | 72 |
| previous | 0.929 | 1.625 | 25.79 | 0.000 | 2.89 | 0.89 | — | 17723/17723 | 1 |
| incremental | 0.866 | 1.583 | 19.96 | 0.000 | 1.50 | 0.71 | — | 17723/17723 | 1 |
| vecto | 58.580 | 74.588 | 1646.46 | 0.001 | 15.82 | 2.01 | — | 0/17723 | 72 |
| vecto-main | 59.382 | 69.263 | 1636.79 | 0.001 | 16.59 | 2.01 | — | 0/17723 | 72 |
| hawk | 58.477 | 67.564 | 1584.67 | 3.167 | 16.58 | 2.00 | — | 0/17723 | 72 |
| qwen-cli | 81.778 | 115.457 | 2890.17 | 0.000 | 60.27 | 47.47 | — | 0/17723 | — |
| qwen-stock | 59.963 | 68.605 | 1652.63 | 0.000 | 15.90 | 2.00 | — | 0/17723 | 72 |
| split-marked | 77.882 | 85.674 | 2119.25 | 0.000 | 16.07 | 2.05 | — | 0/17723 | 72 |
| split | 17.631 | 25.818 | 477.00 | 0.000 | 4.62 | 0.51 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 29.903 | 38.549 | 638.46 | 0.000 | 9.21 | 1.46 | 0/83 | 0/8602 | 83 |
| previous | 0.617 | 0.620 | 20.50 | 0.000 | 2.91 | 0.99 | 83/83 | 8602/8602 | 1 |
| incremental | 0.609 | 0.611 | 19.29 | 0.000 | 1.83 | 0.96 | 83/83 | 8602/8602 | 0 |
| vecto | 28.682 | 36.593 | 640.42 | 0.000 | 9.24 | 1.47 | 83/83 | 200/8602 | 1 |
| vecto-main | 29.785 | 34.889 | 651.29 | 0.000 | 9.22 | 1.48 | 83/83 | 200/8602 | 1 |
| hawk | 28.467 | 32.879 | 669.79 | 1.184 | 9.28 | 1.46 | 0/83 | 0/8602 | 83 |
| qwen-cli | 36.373 | 47.904 | 910.13 | 0.000 | 33.52 | 23.20 | 83/83 | 200/8602 | — |
| qwen-stock | 29.608 | 35.230 | 676.63 | 0.000 | 9.22 | 1.48 | 83/83 | 200/8602 | 1 |
| split-marked | 36.934 | 44.498 | 839.87 | 0.000 | 9.34 | 1.52 | 83/83 | 200/8602 | 0 |
| split | 9.201 | 14.008 | 200.38 | 0.000 | 4.95 | 0.71 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 3.865 | 6.931 | 112.46 | 0.000 | 1.52 | 0.70 | — | — | 64 |
| previous | 0.058 | 0.060 | 0.83 | 0.000 | 0.52 | 0.34 | — | — | 1 |
| incremental | 0.051 | 0.053 | 0.79 | 0.000 | 0.15 | 0.04 | — | — | 0 |
| vecto | 3.934 | 6.986 | 114.46 | 0.000 | 1.54 | 0.72 | — | — | 64 |
| vecto-main | 3.947 | 6.967 | 116.50 | 0.000 | 1.58 | 0.73 | — | — | 64 |
| hawk | 3.961 | 7.010 | 115.71 | 0.181 | 1.53 | 0.71 | — | — | 64 |
| qwen-cli | 1.084 | 4.113 | 31.37 | 0.000 | 0.48 | 0.02 | — | — | — |
| qwen-stock | 4.399 | 7.470 | 126.50 | 0.000 | 1.56 | 0.71 | — | — | 64 |
| split-marked | 6.228 | 9.295 | 181.96 | 0.000 | 2.08 | 0.76 | — | — | 64 |
| split | 2.428 | 5.447 | 69.54 | 0.000 | 1.82 | 0.64 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 7.103 | 9.323 | 208.92 | 0.000 | 5.15 | 0.92 | — | — | 64 |
| previous | 0.373 | 0.390 | 8.58 | 0.000 | 1.37 | 0.59 | — | — | 1 |
| incremental | 0.103 | 0.105 | 2.29 | 0.000 | 0.58 | 0.14 | — | — | 0 |
| vecto | 7.114 | 9.192 | 208.21 | 0.000 | 5.16 | 0.93 | — | — | 64 |
| vecto-main | 7.407 | 9.538 | 215.75 | 0.000 | 5.23 | 0.94 | — | — | 64 |
| hawk | 7.090 | 9.119 | 203.46 | 0.334 | 5.15 | 0.92 | — | — | 64 |
| qwen-cli | 7.349 | 9.919 | 211.75 | 0.000 | 6.18 | 3.33 | — | — | — |
| qwen-stock | 7.125 | 9.226 | 209.12 | 0.000 | 5.17 | 0.92 | — | — | 64 |
| split-marked | 8.192 | 10.229 | 237.42 | 0.000 | 5.11 | 0.96 | — | — | 64 |
| split | 1.245 | 3.313 | 35.29 | 0.000 | 1.43 | 0.63 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.518 | 2.274 | 13.83 | 0.000 | 1.00 | 0.43 | 0/63 | — | 64 |
| previous | 0.070 | 0.075 | 0.71 | 0.000 | 0.54 | 0.41 | 63/63 | — | 1 |
| incremental | 0.038 | 0.040 | 0.63 | 0.000 | 0.16 | 0.05 | 63/63 | — | 0 |
| vecto | 0.503 | 2.226 | 13.71 | 0.000 | 0.94 | 0.40 | 63/63 | — | 1 |
| vecto-main | 0.694 | 2.530 | 19.37 | 0.000 | 0.95 | 0.41 | 63/63 | — | 1 |
| hawk | 0.554 | 2.254 | 14.83 | 0.074 | 0.99 | 0.41 | 0/63 | — | 64 |
| qwen-cli | 1.910 | 3.796 | 53.12 | 0.000 | 1.02 | 0.76 | 63/63 | — | — |
| qwen-stock | 0.965 | 2.724 | 27.37 | 0.000 | 0.92 | 0.40 | 63/63 | — | 1 |
| split-marked | 2.103 | 3.917 | 59.92 | 0.000 | 2.03 | 0.68 | 63/63 | — | 0 |
| split | 1.596 | 3.313 | 47.42 | 0.000 | 1.30 | 0.36 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 17.323 | 23.028 | 401.62 | 0.000 | 5.48 | 1.20 | 0/2132 | — | 73 |
| previous | 2.148 | 4.482 | 35.04 | 0.000 | 4.54 | 1.24 | 2074/2132 | — | 3 |
| incremental | 1.852 | 4.399 | 41.71 | 0.000 | 3.66 | 1.24 | 2130/2132 | — | 0 |
| vecto | 2.074 | 4.433 | 34.13 | 0.000 | 4.23 | 1.12 | 2067/2132 | — | 3 |
| vecto-main | 2.259 | 4.081 | 35.00 | 0.000 | 4.81 | 1.17 | 2067/2132 | — | 3 |
| hawk | 2.348 | 4.347 | 47.12 | 0.865 | 4.58 | 1.17 | 1989/2132 | — | 2 |
| qwen-cli | 2.248 | 3.889 | 33.00 | 0.000 | 4.87 | 1.87 | 2072/2132 | — | — |
| qwen-stock | 2.587 | 4.254 | 35.92 | 0.000 | 4.57 | 1.18 | 2072/2132 | — | 3 |
| split-marked | 4.481 | 6.530 | 69.54 | 0.000 | 5.16 | 1.28 | 2072/2132 | — | 2 |
| split | 2.597 | 4.087 | 41.46 | 0.000 | 4.49 | 0.89 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 3.815 | 5.899 | 137.58 | 0.000 | 4.57 | 0.85 | 0/2526 | — | 52 |
| previous | 0.070 | 0.073 | 1.62 | 0.000 | 0.33 | 0.06 | 2526/2526 | — | 0 |
| incremental | 0.072 | 0.074 | 1.71 | 0.000 | 0.36 | 0.09 | 2526/2526 | — | 0 |
| vecto | 0.245 | 0.253 | 5.79 | 0.000 | 1.55 | 0.78 | 2526/2526 | — | 1 |
| vecto-main | 0.240 | 0.261 | 5.75 | 0.000 | 1.54 | 0.79 | 2526/2526 | — | 1 |
| hawk | 0.430 | 1.912 | 11.71 | 0.233 | 1.78 | 0.96 | 2425/2526 | — | 2 |
| qwen-cli | 0.596 | 2.087 | 15.42 | 0.000 | 1.53 | 0.86 | 2526/2526 | — | — |
| qwen-stock | 0.515 | 1.990 | 14.54 | 0.000 | 1.61 | 0.94 | 2526/2526 | — | 1 |
| split-marked | 1.273 | 2.792 | 37.08 | 0.000 | 2.59 | 0.88 | 2526/2526 | — | 0 |
| split | 0.810 | 2.311 | 25.04 | 0.000 | 1.46 | 0.65 | — | — | — |

### cue-review

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.253 | 7.611 | 138.17 | 0.000 | 6.10 | 1.54 | — | — | 79 |
| previous | 0.357 | 1.660 | 14.33 | 0.000 | 2.77 | 1.50 | — | — | 2 |
| incremental | 0.338 | 1.332 | 13.75 | 0.000 | 2.44 | 1.26 | — | — | 0 |
| vecto | 6.369 | 7.721 | 139.21 | 0.000 | 6.13 | 1.56 | — | — | 79 |
| vecto-main | 6.518 | 7.870 | 145.04 | 0.000 | 6.10 | 1.57 | — | — | 79 |
| hawk | 6.369 | 7.704 | 140.71 | 0.289 | 6.12 | 1.55 | — | — | 79 |
| qwen-cli | 6.696 | 8.449 | 145.83 | 0.000 | 6.57 | 3.19 | — | — | — |
| qwen-stock | 6.486 | 7.813 | 142.83 | 0.000 | 6.12 | 1.55 | — | — | 79 |
| split-marked | 7.435 | 8.740 | 165.87 | 0.000 | 6.11 | 1.60 | — | — | 79 |
| split | 1.214 | 2.543 | 29.83 | 0.000 | 2.12 | 0.67 | — | — | — |

### last-bus

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.222 | 2.832 | 23.83 | 0.000 | 4.29 | 1.84 | 0/201 | — | 107 |
| previous | 0.461 | 1.482 | 19.54 | 0.000 | 1.94 | 0.99 | 201/201 | — | 7 |
| incremental | 0.437 | 1.453 | 17.46 | 0.000 | 1.81 | 0.96 | 201/201 | — | 0 |
| vecto | 0.704 | 1.692 | 16.71 | 0.000 | 3.12 | 1.56 | 190/201 | — | 25 |
| vecto-main | 0.707 | 1.906 | 16.88 | 0.000 | 3.22 | 1.58 | 190/201 | — | 25 |
| hawk | 1.210 | 2.667 | 21.21 | 0.064 | 3.72 | 1.45 | 44/201 | — | 81 |
| qwen-cli | 0.651 | 1.653 | 12.83 | 0.000 | 3.13 | 1.71 | 197/201 | — | — |
| qwen-stock | 0.572 | 1.718 | 12.50 | 0.000 | 3.00 | 1.55 | 197/201 | — | 25 |
| split-marked | 1.114 | 2.324 | 23.71 | 0.000 | 3.90 | 1.62 | 198/201 | — | 24 |
| split | 0.590 | 1.671 | 12.46 | 0.000 | 2.79 | 1.33 | — | — | — |

### transfer-guide

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.021 | 9.644 | 149.71 | 0.000 | 5.13 | 0.91 | 0/2271 | — | 94 |
| previous | 1.749 | 3.605 | 123.96 | 0.000 | 3.18 | 0.91 | 1971/2271 | — | 12 |
| incremental | 1.588 | 3.942 | 79.04 | 0.000 | 2.76 | 0.95 | 2263/2271 | — | 2 |
| vecto | 7.158 | 10.422 | 155.67 | 0.000 | 5.15 | 0.92 | 0/2271 | — | 94 |
| vecto-main | 6.374 | 8.394 | 129.46 | 0.000 | 5.16 | 0.93 | 0/2271 | — | 94 |
| hawk | 0.917 | 2.273 | 15.79 | 0.219 | 2.55 | 0.91 | 2091/2271 | — | 4 |
| qwen-cli | 7.466 | 9.425 | 149.96 | 0.000 | 6.00 | 3.50 | 0/2271 | — | — |
| qwen-stock | 6.057 | 8.844 | 118.96 | 0.000 | 5.15 | 0.91 | 0/2271 | — | 94 |
| split-marked | 8.276 | 10.960 | 161.63 | 0.000 | 5.15 | 0.98 | 0/2271 | — | 94 |
| split | 2.379 | 4.837 | 43.62 | 0.000 | 4.95 | 0.72 | — | — | — |

### departure-board

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 37.794 | 49.850 | 684.17 | 0.000 | 8.58 | 1.38 | 0/102 | 0/13270 | 103 |
| previous | 1.250 | 4.922 | 34.25 | 0.000 | 3.21 | 1.20 | 102/102 | 13270/13270 | 1 |
| incremental | 0.800 | 1.356 | 16.25 | 0.000 | 2.06 | 1.06 | 102/102 | 13270/13270 | 0 |
| vecto | 38.713 | 48.464 | 690.79 | 0.001 | 8.65 | 1.39 | 0/102 | 0/13270 | 103 |
| vecto-main | 38.940 | 47.264 | 690.17 | 0.001 | 8.68 | 1.40 | 0/102 | 0/13270 | 103 |
| hawk | 37.587 | 45.779 | 706.46 | 1.271 | 8.93 | 1.35 | 0/102 | 0/13270 | 103 |
| qwen-cli | 52.642 | 71.391 | 1142.04 | 0.000 | 36.59 | 29.27 | 102/102 | 0/13270 | — |
| qwen-stock | 38.473 | 45.775 | 718.21 | 0.000 | 8.62 | 1.39 | 102/102 | 0/13270 | 1 |
| split-marked | 48.615 | 56.739 | 904.08 | 0.000 | 9.40 | 1.54 | 102/102 | 0/13270 | 0 |
| split | 11.716 | 17.380 | 203.62 | 0.000 | 4.55 | 0.62 | — | — | — |

### dispatch-log

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 5.140 | 9.883 | 157.42 | 0.000 | 3.94 | 0.84 | 0/1932 | — | 63 |
| previous | 0.138 | 0.289 | 9.25 | 0.000 | 1.19 | 0.66 | 1932/1932 | — | 1 |
| incremental | 0.114 | 0.176 | 4.00 | 0.000 | 0.54 | 0.10 | 1932/1932 | — | 0 |
| vecto | 0.369 | 1.087 | 16.83 | 0.000 | 1.44 | 0.77 | 1932/1932 | — | 3 |
| vecto-main | 0.386 | 1.437 | 17.54 | 0.000 | 1.57 | 0.78 | 1932/1932 | — | 3 |
| hawk | 0.698 | 2.560 | 24.12 | 0.271 | 1.80 | 0.96 | 1812/1932 | — | 5 |
| qwen-cli | 0.992 | 3.955 | 37.83 | 0.000 | 1.67 | 0.86 | 1932/1932 | — | — |
| qwen-stock | 0.858 | 3.713 | 31.79 | 0.000 | 1.66 | 0.95 | 1932/1932 | — | 3 |
| split-marked | 1.481 | 5.492 | 46.63 | 0.000 | 2.44 | 0.85 | 1932/1932 | — | 2 |
| split | 0.959 | 4.087 | 33.25 | 0.000 | 1.54 | 0.65 | — | — | — |

### display-preview

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.962 | 4.018 | 27.25 | 0.000 | 2.60 | 0.77 | 0/218 | — | 71 |
| previous | 0.186 | 0.349 | 15.54 | 0.000 | 1.38 | 0.70 | 218/218 | — | 1 |
| incremental | 0.197 | 0.536 | 5.96 | 0.000 | 0.77 | 0.46 | 218/218 | — | 0 |
| vecto | 0.348 | 1.058 | 10.96 | 0.000 | 1.68 | 0.73 | 218/218 | — | 1 |
| vecto-main | 0.376 | 1.094 | 14.33 | 0.000 | 1.60 | 0.74 | 218/218 | — | 1 |
| hawk | 0.957 | 4.015 | 31.50 | 0.073 | 2.19 | 0.78 | 78/218 | — | 32 |
| qwen-cli | 1.208 | 4.255 | 41.04 | 0.000 | 1.49 | 0.97 | 218/218 | — | — |
| qwen-stock | 0.692 | 2.346 | 21.88 | 0.000 | 1.58 | 0.73 | 218/218 | — | 1 |
| split-marked | 1.311 | 4.425 | 43.38 | 0.000 | 2.15 | 0.79 | 218/218 | — | 0 |
| split | 0.993 | 4.014 | 29.92 | 0.000 | 1.77 | 0.66 | — | — | — |

### inspections

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 16.099 | 29.413 | 135.33 | 0.000 | 5.33 | 0.98 | 0/1 | — | 217 |
| previous | 1.209 | 3.952 | 18.92 | 0.000 | 2.93 | 0.91 | 1/1 | — | 5 |
| incremental | 1.141 | 2.989 | 15.29 | 0.000 | 3.01 | 0.89 | 1/1 | — | 5 |
| vecto | 16.795 | 24.627 | 137.29 | 0.000 | 5.36 | 0.99 | 0/1 | — | 217 |
| vecto-main | 17.730 | 24.937 | 156.92 | 0.001 | 5.45 | 1.01 | 0/1 | — | 217 |
| hawk | 16.179 | 23.160 | 149.13 | 0.260 | 5.36 | 0.98 | 0/1 | — | 217 |
| qwen-cli | 17.704 | 19.985 | 151.21 | 0.000 | 12.36 | 7.22 | 0/1 | — | — |
| qwen-stock | 16.219 | 23.166 | 145.58 | 0.000 | 5.28 | 0.98 | 0/1 | — | 217 |
| split-marked | 27.496 | 48.356 | 230.62 | 0.000 | 5.34 | 0.99 | 0/1 | — | 217 |
| split | 11.081 | 16.933 | 101.04 | 0.000 | 4.97 | 0.74 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
