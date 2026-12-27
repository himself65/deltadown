# Incremental Marked benchmark

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 20 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

[Mixed Markdown and chunk-size analysis](../BENCHMARK.md#mixed-markdown) · [Full-source controls](cross-project.md)

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the pre-optimization build](https://github.com/himself65/marked-incremental/commit/bc84fdff0a9c0bed57b880753447e4c622f13448). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

### Original workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.971 | 1.654 | 17.489 | 1.670 | 1.759 | 1.74× | 17.17× | 1.60× | 1.80× | 20/20 |
| table-500 | 29034 | 72 | 1.657 | 2.006 | 124.809 | 131.139 | 133.207 | 1.14× | 74.28× | 75.59× | 76.33× | 20/20 |
| table-random-200 | 12149 | 83 | 1.190 | 1.262 | 56.451 | 54.344 | 53.106 | 1.05× | 46.69× | 44.68× | 43.32× | 20/20 |
| plain-long | 11896 | 64 | 0.099 | 0.121 | 7.260 | 7.269 | 7.265 | 1.24× | 73.69× | 74.54× | 72.89× | 20/20 |
| rich-long | 5675 | 64 | 0.172 | 0.660 | 11.963 | 12.013 | 12.633 | 3.86× | 70.24× | 69.05× | 72.07× | 20/20 |
| fence-long | 11212 | 64 | 0.195 | 0.158 | 0.932 | 0.905 | 1.162 | 0.76× | 4.79× | 4.69× | 6.04× | 20/20 |
| late-defs | 5430 | 73 | 4.454 | 4.848 | 40.048 | 5.328 | 4.938 | 1.15× | 8.61× | 1.20× | 1.12× | 15/20 |
| short-paragraphs | 6943 | 52 | 0.129 | 0.127 | 6.174 | 0.451 | 0.451 | 0.97× | 46.65× | 3.24× | 3.50× | 20/20 |

### Additional rail workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| cue-review | 6355 | 79 | 0.726 | 0.735 | 11.045 | 10.916 | 11.311 | 1.05× | 15.89× | 15.41× | 15.61× | 20/20 |
| last-bus | 324 | 107 | 0.900 | 1.007 | 2.483 | 1.382 | 1.415 | 1.15× | 2.74× | 1.52× | 1.55× | 20/20 |
| transfer-guide | 2953 | 94 | 3.270 | 3.381 | 13.740 | 12.108 | 12.323 | 1.04× | 4.01× | 3.95× | 3.96× | 20/20 |
| departure-board | 14087 | 103 | 1.282 | 2.378 | 65.454 | 64.883 | 67.872 | 1.83× | 52.24× | 50.62× | 53.92× | 20/20 |
| dispatch-log | 8472 | 63 | 0.150 | 0.195 | 7.158 | 0.530 | 0.555 | 1.37× | 49.09× | 3.52× | 4.01× | 20/20 |
| display-preview | 8894 | 71 | 0.335 | 0.283 | 1.609 | 0.551 | 0.599 | 0.81× | 4.88× | 1.67× | 1.87× | 20/20 |
| inspections | 3755 | 217 | 2.727 | 2.749 | 33.150 | 35.462 | 38.890 | 0.95× | 12.64× | 12.73× | 13.66× | 20/20 |

## Full HTML through parse()

The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran 12 measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.

| Input | Verified prefixes | Stock ms | Previous ms | Current ms | vs stock | vs previous | Wins vs stock | Wins vs previous | Current p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 16.268 | 1.922 | 1.379 | 13.35× | 1.35× | 12/12 | 9/12 | 59.54 |
| table-500 | 72 | 112.363 | 5.073 | 5.277 | 23.33× | 1.02× | 12/12 | 8/12 | 120.75 |
| table-random-200 | 83 | 47.289 | 2.463 | 2.330 | 20.02× | 1.08× | 12/12 | 10/12 | 47.58 |
| plain-long | 64 | 5.529 | 0.318 | 0.317 | 17.48× | 1.00× | 12/12 | 6/12 | 8.04 |
| rich-long | 64 | 8.757 | 0.647 | 0.356 | 24.31× | 1.79× | 12/12 | 12/12 | 8.25 |
| fence-long | 64 | 1.482 | 0.379 | 0.373 | 3.96× | 1.02× | 12/12 | 8/12 | 7.88 |
| late-defs | 73 | 15.354 | 2.112 | 1.598 | 9.75× | 1.34× | 12/12 | 12/12 | 27.79 |
| short-paragraphs | 52 | 3.865 | 0.271 | 0.278 | 14.42× | 0.93× | 12/12 | 4/12 | 8.58 |
| cue-review | 79 | 7.298 | 0.580 | 0.621 | 11.92× | 0.96× | 12/12 | 4/12 | 15.46 |
| last-bus | 107 | 0.921 | 0.362 | 0.282 | 3.24× | 1.29× | 12/12 | 11/12 | 11.50 |
| transfer-guide | 94 | 6.415 | 1.733 | 1.263 | 5.14× | 1.37× | 12/12 | 11/12 | 45.96 |
| departure-board | 103 | 45.533 | 2.942 | 2.558 | 18.05× | 1.16× | 12/12 | 12/12 | 40.96 |
| dispatch-log | 63 | 4.859 | 0.342 | 0.325 | 15.12× | 1.05× | 12/12 | 7/12 | 9.08 |
| display-preview | 71 | 1.054 | 0.335 | 0.327 | 3.27× | 1.00× | 12/12 | 6/12 | 8.87 |
| inspections | 217 | 20.729 | 1.780 | 1.475 | 14.25× | 1.24× | 12/12 | 9/12 | 16.00 |

[Raw HTML timings](html.json) · [HTML metrics](html-summary.json)

## Prefix agreement and reuse

Full checks include the array metadata. Payload compares only array elements. Links compares the link dictionary. End compares the final payload after an explicit close where available. Raw split checks use a fresh splitter as their own reference.

| Arm | Full checks | Payload | Links | End payload | Full inputs | Lexer units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 1267 | 5223468 |
| previous | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 38 | 174576 |
| incremental | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 8 | 137465 |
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
| mixed-gfm | 2032/2032 | 223/223 | 98/112 | 0 | 0 | 0 | 2 | 0 | 0 | 49 | 0 | 0 | 0 | 0 | 1442 | 151622 |
| table-500 | — | 17723/17723 | — | 1 | 0 | 0 | 71 | 0 | 0 | 15 | 12 | 35 | 212 | 30838 | 31453 | 1059714 |
| table-random-200 | 83/83 | 8602/8602 | — | 0 | 0 | 0 | 80 | 0 | 0 | 17 | 4 | 32 | 247 | 14607 | 15175 | 537594 |
| plain-long | — | — | — | 0 | 0 | 0 | 0 | 63 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 386592 |
| rich-long | — | — | 12120/12126 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 184406 |
| fence-long | 63/63 | — | — | 0 | 0 | 0 | 0 | 62 | 0 | 1 | 0 | 0 | 0 | 0 | 11349 | 364360 |
| late-defs | 2130/2132 | — | — | 0 | 2 | 2 | 0 | 1 | 0 | 152 | 24 | 113 | 4221 | 0 | 13896 | 208029 |
| short-paragraphs | 2526/2526 | — | — | 0 | 0 | 0 | 0 | 0 | 52 | 0 | 0 | 0 | 0 | 0 | 0 | 183964 |
| cue-review | — | — | 7364/7368 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 52 | 8004 | 0 | 8004 | 244965 |
| last-bus | 201/201 | — | 46/48 | 0 | 0 | 0 | 0 | 40 | 0 | 52 | 16 | 0 | 0 | 0 | 1870 | 16476 |
| transfer-guide | 2263/2271 | — | 0/73 | 2 | 12 | 10 | 0 | 0 | 0 | 43 | 0 | 130 | 10226 | 0 | 16691 | 142347 |
| departure-board | 102/102 | 13270/13270 | — | 0 | 0 | 0 | 102 | 0 | 0 | 20 | 2 | 32 | 279 | 16526 | 17230 | 745981 |
| dispatch-log | 1932/1932 | — | 0/1 | 0 | 0 | 0 | 0 | 17 | 44 | 0 | 0 | 0 | 0 | 0 | 0 | 252964 |
| display-preview | 218/218 | — | — | 0 | 0 | 0 | 0 | 68 | 0 | 1 | 1 | 0 | 0 | 0 | 9097 | 339909 |
| inspections | 1/1 | — | — | 5 | 0 | 0 | 0 | 122 | 0 | 132 | 85 | 0 | 0 | 0 | 11258 | 404545 |

## Eligible comparisons by document

Include a document only if all its complete tokens and links agree with stock Marked at every update and close. Each document contributes one paired wall-time median. A win means this library took less time. The local Qwen stock and Streamdown with Marked adapters are experiments with a shared engine. The raw splitter has no token output.

| Control | Eligible documents | Wins | Smallest speedup | Largest speedup |
| --- | ---: | ---: | ---: | ---: |
| full | 15/15 | 15/15 | 2.74× | 74.28× |
| previous | 15/15 | 11/15 | 0.76× | 3.86× |
| vecto | 15/15 | 15/15 | 1.20× | 75.59× |
| vecto-main | 15/15 | 15/15 | 1.12× | 76.33× |
| hawk | 0/15 | — | — | — |
| qwen-cli | 0/15 | — | — | — |
| qwen-stock | 1/15 | 1/1 | 4.10× | 4.10× |
| split-marked | 15/15 | 15/15 | 2.42× | 118.36× |

## Per-case results

Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.

### mixed-gfm

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 17.489 | 22.234 | 661.50 | 0.001 | 5.43 | 1.21 | 0/2032 | 0/223 | 61 |
| previous | 1.654 | 3.590 | 66.62 | 0.001 | 2.11 | 1.08 | 2032/2032 | 223/223 | 1 |
| incremental | 0.971 | 2.586 | 50.21 | 0.001 | 1.72 | 1.04 | 2032/2032 | 223/223 | 0 |
| vecto | 1.670 | 3.612 | 77.17 | 0.001 | 2.30 | 1.00 | 2024/2032 | 222/223 | 1 |
| vecto-main | 1.759 | 4.065 | 74.42 | 0.001 | 2.13 | 1.02 | 2024/2032 | 222/223 | 1 |
| hawk | 2.471 | 4.085 | 78.75 | 0.796 | 2.80 | 1.16 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 2.359 | 4.075 | 98.12 | 0.000 | 2.26 | 1.22 | 2030/2032 | 222/223 | — |
| qwen-stock | 1.759 | 3.735 | 61.79 | 0.000 | 2.08 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 3.892 | 6.192 | 142.42 | 0.000 | 3.06 | 1.07 | 2031/2032 | 222/223 | 0 |
| split | 2.127 | 3.899 | 68.08 | 0.000 | 1.70 | 0.75 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 124.809 | 136.914 | 3541.17 | 0.001 | 16.31 | 1.99 | — | 0/17723 | 72 |
| previous | 2.006 | 5.566 | 63.87 | 0.001 | 2.69 | 0.92 | — | 17723/17723 | 1 |
| incremental | 1.657 | 5.021 | 52.92 | 0.001 | 2.22 | 0.84 | — | 17723/17723 | 1 |
| vecto | 131.139 | 139.863 | 3651.92 | 0.001 | 16.24 | 2.01 | — | 0/17723 | 72 |
| vecto-main | 133.207 | 136.983 | 3938.21 | 0.001 | 16.60 | 2.02 | — | 0/17723 | 72 |
| hawk | 127.506 | 135.945 | 3987.21 | 7.341 | 16.60 | 2.00 | — | 0/17723 | 72 |
| qwen-cli | 190.493 | 229.769 | 6670.25 | 0.000 | 62.77 | 47.47 | — | 0/17723 | — |
| qwen-stock | 132.399 | 137.871 | 4120.37 | 0.001 | 16.28 | 2.00 | — | 0/17723 | 72 |
| split-marked | 163.872 | 171.314 | 4845.50 | 0.001 | 17.10 | 2.05 | — | 0/17723 | 72 |
| split | 37.833 | 47.691 | 1081.83 | 0.000 | 4.65 | 0.51 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 56.451 | 70.915 | 1256.71 | 0.001 | 9.26 | 1.46 | 0/83 | 0/8602 | 83 |
| previous | 1.262 | 5.410 | 60.42 | 0.001 | 2.49 | 0.99 | 83/83 | 8602/8602 | 1 |
| incremental | 1.190 | 4.514 | 65.00 | 0.001 | 1.95 | 0.97 | 83/83 | 8602/8602 | 0 |
| vecto | 54.344 | 64.005 | 1232.83 | 0.001 | 9.31 | 1.47 | 83/83 | 200/8602 | 1 |
| vecto-main | 53.106 | 60.593 | 1212.25 | 0.001 | 9.23 | 1.48 | 83/83 | 200/8602 | 1 |
| hawk | 54.367 | 60.680 | 1225.58 | 2.170 | 9.40 | 1.47 | 0/83 | 0/8602 | 83 |
| qwen-cli | 70.564 | 87.691 | 1639.12 | 0.000 | 33.23 | 23.20 | 83/83 | 200/8602 | — |
| qwen-stock | 52.939 | 58.749 | 1213.67 | 0.000 | 9.24 | 1.48 | 83/83 | 200/8602 | 1 |
| split-marked | 72.109 | 79.397 | 1646.25 | 0.000 | 9.34 | 1.52 | 83/83 | 200/8602 | 0 |
| split | 17.215 | 24.532 | 388.87 | 0.000 | 5.06 | 0.72 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 7.260 | 12.562 | 213.71 | 0.000 | 1.52 | 0.70 | — | — | 64 |
| previous | 0.121 | 0.233 | 1.58 | 0.001 | 0.72 | 0.34 | — | — | 1 |
| incremental | 0.099 | 0.160 | 1.67 | 0.001 | 0.32 | 0.03 | — | — | 0 |
| vecto | 7.269 | 12.512 | 214.04 | 0.001 | 1.54 | 0.72 | — | — | 64 |
| vecto-main | 7.265 | 12.105 | 215.25 | 0.001 | 1.58 | 0.73 | — | — | 64 |
| hawk | 7.205 | 12.421 | 207.96 | 0.326 | 1.53 | 0.71 | — | — | 64 |
| qwen-cli | 1.959 | 6.854 | 57.46 | 0.000 | 0.48 | 0.02 | — | — | — |
| qwen-stock | 8.100 | 13.050 | 236.83 | 0.000 | 1.59 | 0.71 | — | — | 64 |
| split-marked | 11.631 | 16.474 | 344.92 | 0.000 | 2.08 | 0.76 | — | — | 64 |
| split | 4.621 | 9.559 | 133.00 | 0.000 | 1.82 | 0.64 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 11.963 | 15.113 | 349.67 | 0.001 | 5.27 | 0.92 | — | — | 64 |
| previous | 0.660 | 1.597 | 22.21 | 0.001 | 1.27 | 0.59 | — | — | 1 |
| incremental | 0.172 | 0.319 | 4.08 | 0.000 | 0.54 | 0.13 | — | — | 0 |
| vecto | 12.013 | 14.878 | 361.46 | 0.001 | 5.18 | 0.93 | — | — | 64 |
| vecto-main | 12.633 | 15.507 | 374.21 | 0.001 | 5.13 | 0.94 | — | — | 64 |
| hawk | 11.990 | 14.723 | 349.29 | 0.574 | 5.16 | 0.92 | — | — | 64 |
| qwen-cli | 13.038 | 16.593 | 375.42 | 0.000 | 6.17 | 3.38 | — | — | — |
| qwen-stock | 12.227 | 14.788 | 364.87 | 0.001 | 5.17 | 0.93 | — | — | 64 |
| split-marked | 14.035 | 16.839 | 402.96 | 0.001 | 5.19 | 0.99 | — | — | 64 |
| split | 2.021 | 4.971 | 57.46 | 0.000 | 1.43 | 0.63 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.932 | 3.724 | 28.08 | 0.000 | 1.00 | 0.43 | 0/63 | — | 64 |
| previous | 0.158 | 0.245 | 1.08 | 0.000 | 0.55 | 0.41 | 63/63 | — | 1 |
| incremental | 0.195 | 0.358 | 0.92 | 0.000 | 0.43 | 0.34 | 63/63 | — | 0 |
| vecto | 0.905 | 3.707 | 36.96 | 0.001 | 0.94 | 0.40 | 63/63 | — | 1 |
| vecto-main | 1.162 | 4.197 | 40.75 | 0.001 | 0.95 | 0.41 | 63/63 | — | 1 |
| hawk | 1.088 | 3.861 | 38.71 | 0.115 | 1.03 | 0.44 | 0/63 | — | 64 |
| qwen-cli | 3.406 | 6.308 | 99.96 | 0.001 | 1.02 | 0.76 | 63/63 | — | — |
| qwen-stock | 1.634 | 4.729 | 55.00 | 0.000 | 0.92 | 0.40 | 63/63 | — | 1 |
| split-marked | 3.837 | 7.100 | 120.88 | 0.000 | 2.04 | 0.69 | 63/63 | — | 0 |
| split | 3.031 | 5.931 | 93.96 | 0.000 | 1.31 | 0.36 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 40.048 | 51.257 | 956.62 | 0.001 | 5.50 | 1.20 | 0/2132 | — | 73 |
| previous | 4.848 | 9.337 | 102.54 | 0.001 | 4.71 | 1.49 | 2074/2132 | — | 3 |
| incremental | 4.454 | 8.691 | 173.13 | 0.001 | 3.31 | 1.22 | 2130/2132 | — | 0 |
| vecto | 5.328 | 11.118 | 129.96 | 0.001 | 4.23 | 1.12 | 2067/2132 | — | 3 |
| vecto-main | 4.938 | 8.770 | 126.25 | 0.001 | 4.52 | 1.14 | 2067/2132 | — | 3 |
| hawk | 5.903 | 9.400 | 148.83 | 1.850 | 4.86 | 1.18 | 1989/2132 | — | 2 |
| qwen-cli | 5.342 | 8.556 | 145.38 | 0.000 | 5.14 | 1.81 | 2072/2132 | — | — |
| qwen-stock | 5.403 | 9.803 | 138.04 | 0.001 | 4.33 | 1.20 | 2072/2132 | — | 3 |
| split-marked | 11.011 | 16.518 | 233.83 | 0.000 | 5.17 | 1.26 | 2072/2132 | — | 2 |
| split | 5.770 | 9.837 | 153.50 | 0.000 | 4.24 | 0.89 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.174 | 9.735 | 218.92 | 0.000 | 4.58 | 0.86 | 0/2526 | — | 52 |
| previous | 0.127 | 0.238 | 4.25 | 0.000 | 0.31 | 0.06 | 2526/2526 | — | 0 |
| incremental | 0.129 | 0.262 | 3.25 | 0.000 | 0.37 | 0.08 | 2526/2526 | — | 0 |
| vecto | 0.451 | 0.745 | 13.96 | 0.000 | 1.46 | 0.78 | 2526/2526 | — | 1 |
| vecto-main | 0.451 | 1.177 | 17.50 | 0.000 | 1.68 | 0.79 | 2526/2526 | — | 1 |
| hawk | 0.723 | 3.107 | 28.67 | 0.389 | 1.78 | 0.96 | 2425/2526 | — | 2 |
| qwen-cli | 1.093 | 3.484 | 41.00 | 0.000 | 1.74 | 0.87 | 2526/2526 | — | — |
| qwen-stock | 0.911 | 3.240 | 29.71 | 0.000 | 1.59 | 0.94 | 2526/2526 | — | 1 |
| split-marked | 2.212 | 4.625 | 68.83 | 0.000 | 2.57 | 0.87 | 2526/2526 | — | 0 |
| split | 1.384 | 3.652 | 43.42 | 0.000 | 1.46 | 0.65 | — | — | — |

### cue-review

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 11.045 | 13.105 | 270.54 | 0.001 | 6.11 | 1.55 | — | — | 79 |
| previous | 0.735 | 2.857 | 38.96 | 0.001 | 2.77 | 1.50 | — | — | 2 |
| incremental | 0.726 | 2.795 | 32.25 | 0.001 | 1.98 | 0.98 | — | — | 0 |
| vecto | 10.916 | 13.016 | 253.29 | 0.001 | 6.13 | 1.56 | — | — | 79 |
| vecto-main | 11.311 | 13.286 | 265.88 | 0.001 | 6.07 | 1.57 | — | — | 79 |
| hawk | 10.760 | 12.924 | 250.29 | 0.473 | 6.08 | 1.55 | — | — | 79 |
| qwen-cli | 11.688 | 14.432 | 278.38 | 0.000 | 6.52 | 3.18 | — | — | — |
| qwen-stock | 10.909 | 13.072 | 261.33 | 0.001 | 6.12 | 1.55 | — | — | 79 |
| split-marked | 12.504 | 14.666 | 289.08 | 0.000 | 6.10 | 1.60 | — | — | 79 |
| split | 2.085 | 4.208 | 50.75 | 0.000 | 2.12 | 0.67 | — | — | — |

### last-bus

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 2.483 | 5.780 | 52.42 | 0.000 | 4.27 | 1.84 | 0/201 | — | 107 |
| previous | 1.007 | 2.768 | 37.08 | 0.001 | 1.93 | 0.99 | 201/201 | — | 7 |
| incremental | 0.900 | 2.622 | 32.21 | 0.000 | 1.80 | 0.94 | 201/201 | — | 0 |
| vecto | 1.382 | 3.058 | 39.04 | 0.001 | 3.12 | 1.56 | 190/201 | — | 25 |
| vecto-main | 1.415 | 3.756 | 33.33 | 0.001 | 3.22 | 1.58 | 190/201 | — | 25 |
| hawk | 2.322 | 4.636 | 57.87 | 0.107 | 3.99 | 1.72 | 44/201 | — | 81 |
| qwen-cli | 1.286 | 3.034 | 30.00 | 0.000 | 3.13 | 1.71 | 197/201 | — | — |
| qwen-stock | 1.153 | 3.087 | 27.75 | 0.000 | 3.00 | 1.55 | 197/201 | — | 25 |
| split-marked | 2.150 | 4.443 | 48.54 | 0.000 | 3.90 | 1.62 | 198/201 | — | 24 |
| split | 1.132 | 3.087 | 28.46 | 0.000 | 2.79 | 1.33 | — | — | — |

### transfer-guide

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 13.740 | 17.784 | 298.29 | 0.000 | 5.13 | 0.90 | 0/2271 | — | 94 |
| previous | 3.381 | 6.394 | 229.42 | 0.001 | 3.18 | 0.91 | 1971/2271 | — | 12 |
| incremental | 3.270 | 7.705 | 166.79 | 0.001 | 2.87 | 0.97 | 2263/2271 | — | 2 |
| vecto | 12.108 | 16.525 | 295.79 | 0.001 | 5.15 | 0.92 | 0/2271 | — | 94 |
| vecto-main | 12.323 | 17.070 | 280.17 | 0.001 | 5.16 | 0.92 | 0/2271 | — | 94 |
| hawk | 1.974 | 4.206 | 47.83 | 0.403 | 2.55 | 0.91 | 2091/2271 | — | 4 |
| qwen-cli | 13.263 | 17.309 | 316.08 | 0.000 | 6.02 | 3.52 | 0/2271 | — | — |
| qwen-stock | 12.476 | 19.938 | 285.79 | 0.000 | 5.14 | 0.91 | 0/2271 | — | 94 |
| split-marked | 16.797 | 23.825 | 388.88 | 0.000 | 5.15 | 0.98 | 0/2271 | — | 94 |
| split | 4.854 | 8.395 | 110.25 | 0.000 | 4.96 | 0.73 | — | — | — |

### departure-board

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 65.454 | 87.857 | 1229.21 | 0.001 | 8.67 | 1.38 | 0/102 | 0/13270 | 103 |
| previous | 2.378 | 8.338 | 60.75 | 0.001 | 3.20 | 1.22 | 102/102 | 13270/13270 | 1 |
| incremental | 1.282 | 3.840 | 23.87 | 0.001 | 2.31 | 1.07 | 102/102 | 13270/13270 | 0 |
| vecto | 64.883 | 80.878 | 1225.42 | 0.001 | 8.64 | 1.39 | 0/102 | 0/13270 | 103 |
| vecto-main | 67.872 | 82.979 | 1275.63 | 0.001 | 8.81 | 1.40 | 0/102 | 0/13270 | 103 |
| hawk | 64.429 | 76.059 | 1255.92 | 2.160 | 8.53 | 1.37 | 0/102 | 0/13270 | 103 |
| qwen-cli | 90.399 | 118.069 | 1728.37 | 0.001 | 36.12 | 29.26 | 102/102 | 0/13270 | — |
| qwen-stock | 63.835 | 73.075 | 1253.50 | 0.001 | 8.73 | 1.39 | 102/102 | 0/13270 | 1 |
| split-marked | 83.035 | 98.062 | 1628.79 | 0.000 | 9.34 | 1.54 | 102/102 | 0/13270 | 0 |
| split | 19.700 | 28.111 | 363.50 | 0.000 | 4.54 | 0.62 | — | — | — |

### dispatch-log

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 7.158 | 13.114 | 231.46 | 0.000 | 3.93 | 0.84 | 0/1932 | — | 63 |
| previous | 0.195 | 0.403 | 11.38 | 0.001 | 1.21 | 0.66 | 1932/1932 | — | 1 |
| incremental | 0.150 | 0.180 | 5.04 | 0.000 | 0.33 | 0.08 | 1932/1932 | — | 0 |
| vecto | 0.530 | 0.857 | 19.08 | 0.001 | 1.99 | 0.77 | 1932/1932 | — | 3 |
| vecto-main | 0.555 | 1.035 | 20.88 | 0.001 | 1.60 | 0.78 | 1932/1932 | — | 3 |
| hawk | 1.003 | 1.917 | 34.50 | 0.385 | 1.80 | 0.96 | 1812/1932 | — | 5 |
| qwen-cli | 1.315 | 4.877 | 36.29 | 0.000 | 1.52 | 0.86 | 1932/1932 | — | — |
| qwen-stock | 1.194 | 2.840 | 33.21 | 0.000 | 1.61 | 0.95 | 1932/1932 | — | 3 |
| split-marked | 2.172 | 7.314 | 62.83 | 0.000 | 2.44 | 0.85 | 1932/1932 | — | 2 |
| split | 1.294 | 4.258 | 33.96 | 0.000 | 1.54 | 0.65 | — | — | — |

### display-preview

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.609 | 6.097 | 45.21 | 0.000 | 2.33 | 0.77 | 0/218 | — | 71 |
| previous | 0.283 | 0.581 | 9.58 | 0.001 | 1.55 | 0.70 | 218/218 | — | 1 |
| incremental | 0.335 | 0.619 | 28.25 | 0.000 | 1.01 | 0.63 | 218/218 | — | 0 |
| vecto | 0.551 | 1.317 | 23.54 | 0.001 | 1.81 | 0.73 | 218/218 | — | 1 |
| vecto-main | 0.599 | 1.106 | 23.00 | 0.001 | 1.67 | 0.74 | 218/218 | — | 1 |
| hawk | 1.424 | 5.942 | 48.46 | 0.110 | 2.19 | 0.78 | 78/218 | — | 32 |
| qwen-cli | 1.929 | 6.473 | 64.42 | 0.000 | 1.49 | 0.97 | 218/218 | — | — |
| qwen-stock | 1.031 | 3.543 | 32.21 | 0.000 | 1.58 | 0.73 | 218/218 | — | 1 |
| split-marked | 2.227 | 6.719 | 75.58 | 0.000 | 2.15 | 0.79 | 218/218 | — | 0 |
| split | 1.604 | 5.998 | 51.37 | 0.000 | 1.77 | 0.66 | — | — | — |

### inspections

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 33.150 | 57.145 | 305.71 | 0.001 | 5.30 | 0.98 | 0/1 | — | 217 |
| previous | 2.749 | 6.563 | 41.42 | 0.001 | 3.47 | 0.95 | 1/1 | — | 5 |
| incremental | 2.727 | 6.242 | 44.71 | 0.001 | 2.82 | 0.93 | 1/1 | — | 5 |
| vecto | 35.462 | 50.837 | 341.63 | 0.001 | 5.31 | 0.99 | 0/1 | — | 217 |
| vecto-main | 38.890 | 53.904 | 354.50 | 0.001 | 5.29 | 1.01 | 0/1 | — | 217 |
| hawk | 35.709 | 49.868 | 363.21 | 0.516 | 5.29 | 0.98 | 0/1 | — | 217 |
| qwen-cli | 37.051 | 40.441 | 338.33 | 0.001 | 12.34 | 7.22 | 0/1 | — | — |
| qwen-stock | 34.421 | 47.376 | 320.83 | 0.001 | 5.22 | 0.98 | 0/1 | — | 217 |
| split-marked | 59.428 | 101.579 | 565.96 | 0.001 | 5.70 | 1.00 | 0/1 | — | 217 |
| split | 23.728 | 36.665 | 214.00 | 0.000 | 5.00 | 0.71 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
