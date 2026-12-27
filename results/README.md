# Incremental Marked benchmark

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 20 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

[Mixed Markdown and chunk-size analysis](../BENCHMARK.md#mixed-markdown) · [P4 vs P3](phase.md) · [Full-source controls](cross-project.md)

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the pre-optimization build](https://github.com/himself65/marked-incremental/commit/bc84fdff0a9c0bed57b880753447e4c622f13448). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

### Original workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.666 | 1.344 | 13.737 | 1.468 | 1.409 | 2.08× | 20.40× | 2.02× | 2.02× | 19/20 |
| table-500 | 29034 | 72 | 1.573 | 1.901 | 120.001 | 118.280 | 119.386 | 1.19× | 74.86× | 77.18× | 77.17× | 20/20 |
| table-random-200 | 12149 | 83 | 1.035 | 1.001 | 46.270 | 47.279 | 49.483 | 0.99× | 46.70× | 46.31× | 47.59× | 20/20 |
| plain-long | 11896 | 64 | 0.072 | 0.094 | 5.003 | 5.067 | 5.165 | 1.30× | 69.78× | 69.65× | 71.48× | 20/20 |
| rich-long | 5675 | 64 | 0.139 | 0.502 | 9.304 | 9.490 | 9.795 | 3.67× | 65.43× | 66.84× | 69.28× | 20/20 |
| fence-long | 11212 | 64 | 0.055 | 0.106 | 0.688 | 0.676 | 0.918 | 1.90× | 12.62× | 12.88× | 16.99× | 20/20 |
| late-defs | 5430 | 73 | 3.050 | 3.706 | 26.398 | 3.385 | 3.810 | 1.11× | 8.61× | 1.13× | 1.23× | 15/20 |
| short-paragraphs | 6943 | 52 | 0.129 | 0.133 | 6.009 | 0.419 | 0.401 | 0.98× | 47.54× | 2.99× | 3.10× | 20/20 |

### Additional rail workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| cue-review | 6355 | 79 | 0.770 | 0.766 | 12.336 | 12.612 | 12.771 | 0.99× | 15.74× | 16.56× | 17.17× | 20/20 |
| last-bus | 324 | 107 | 0.921 | 0.977 | 2.467 | 1.473 | 1.351 | 1.07× | 2.66× | 1.57× | 1.43× | 17/20 |
| transfer-guide | 2953 | 94 | 2.938 | 3.390 | 10.656 | 12.110 | 11.235 | 1.11× | 4.11× | 4.07× | 3.77× | 20/20 |
| departure-board | 14087 | 103 | 1.140 | 1.921 | 53.687 | 53.868 | 53.009 | 1.74× | 47.79× | 48.77× | 50.68× | 20/20 |
| dispatch-log | 8472 | 63 | 0.122 | 0.150 | 6.038 | 0.408 | 0.453 | 1.27× | 49.03× | 3.35× | 3.56× | 20/20 |
| display-preview | 8894 | 71 | 0.242 | 0.217 | 1.244 | 0.439 | 0.431 | 0.89× | 4.91× | 1.79× | 1.79× | 20/20 |
| inspections | 3755 | 217 | 2.984 | 2.887 | 32.929 | 36.504 | 36.349 | 0.84× | 12.04× | 13.95× | 12.32× | 20/20 |

## Full HTML through parse()

The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran 12 measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.

| Input | Verified prefixes | Stock ms | Previous ms | Current ms | vs stock | vs previous | Wins vs stock | Wins vs previous | Current p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 10.508 | 1.154 | 0.751 | 13.66× | 1.37× | 12/12 | 10/12 | 25.25 |
| table-500 | 72 | 104.098 | 5.396 | 4.693 | 21.76× | 1.11× | 12/12 | 9/12 | 117.00 |
| table-random-200 | 83 | 57.721 | 2.750 | 2.801 | 20.64× | 1.01× | 12/12 | 9/12 | 51.54 |
| plain-long | 64 | 6.771 | 0.431 | 0.437 | 15.57× | 1.03× | 12/12 | 7/12 | 12.42 |
| rich-long | 64 | 12.313 | 0.954 | 0.515 | 23.49× | 1.84× | 12/12 | 12/12 | 14.42 |
| fence-long | 64 | 1.987 | 0.508 | 0.479 | 4.17× | 1.08× | 12/12 | 9/12 | 12.50 |
| late-defs | 73 | 21.304 | 3.045 | 2.151 | 9.84× | 1.40× | 12/12 | 12/12 | 39.87 |
| short-paragraphs | 52 | 5.560 | 0.399 | 0.398 | 13.74× | 0.97× | 12/12 | 5/12 | 12.58 |
| cue-review | 79 | 11.599 | 0.970 | 0.955 | 11.59× | 0.98× | 12/12 | 5/12 | 26.92 |
| last-bus | 107 | 1.551 | 0.621 | 0.524 | 2.98× | 1.16× | 12/12 | 12/12 | 18.33 |
| transfer-guide | 94 | 9.855 | 2.689 | 2.000 | 5.03× | 1.40× | 12/12 | 11/12 | 76.21 |
| departure-board | 103 | 70.553 | 4.415 | 4.058 | 17.52× | 1.08× | 12/12 | 11/12 | 73.42 |
| dispatch-log | 63 | 6.444 | 0.457 | 0.452 | 13.86× | 1.04× | 12/12 | 8/12 | 12.75 |
| display-preview | 71 | 1.512 | 0.509 | 0.495 | 3.05× | 1.09× | 12/12 | 11/12 | 11.38 |
| inspections | 217 | 26.722 | 2.390 | 1.919 | 14.11× | 1.26× | 12/12 | 12/12 | 20.88 |

[Raw HTML timings](html.json) · [HTML metrics](html-summary.json)

## Prefix agreement and reuse

Full checks include the array metadata. Payload compares only array elements. Links compares the link dictionary. End compares the final payload after an explicit close where available. Raw split checks use a fresh splitter as their own reference.

| Arm | Full checks | Payload | Links | End payload | Full inputs | Lexer units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 1267 | 5223468 |
| previous | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 38 | 174576 |
| incremental | 1267/1267 | 1267/1267 | 1267/1267 | 15/15 | 8 | 120847 |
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
| cue-review | — | — | 7364/7368 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 52 | 8004 | 0 | 8004 | 244965 |
| last-bus | 201/201 | — | 46/48 | 0 | 0 | 0 | 0 | 40 | 0 | 52 | 16 | 0 | 0 | 0 | 1870 | 16476 |
| transfer-guide | 2263/2271 | — | 0/73 | 2 | 12 | 10 | 0 | 0 | 0 | 43 | 0 | 130 | 10226 | 0 | 16691 | 142347 |
| departure-board | 102/102 | 13270/13270 | — | 0 | 0 | 0 | 102 | 0 | 0 | 20 | 2 | 32 | 279 | 16526 | 17230 | 745981 |
| dispatch-log | 1932/1932 | — | 0/1 | 0 | 0 | 0 | 0 | 17 | 44 | 0 | 0 | 0 | 0 | 0 | 0 | 252964 |
| display-preview | 218/218 | — | — | 0 | 0 | 0 | 0 | 68 | 0 | 0 | 1 | 0 | 0 | 0 | 4718 | 339909 |
| inspections | 1/1 | — | — | 5 | 0 | 0 | 0 | 122 | 0 | 132 | 85 | 0 | 0 | 0 | 11258 | 404545 |

## Eligible comparisons by document

Include a document only if all its complete tokens and links agree with stock Marked at every update and close. Each document contributes one paired wall-time median. A win means this library took less time. The local Qwen stock and Streamdown with Marked adapters are experiments with a shared engine. The raw splitter has no token output.

| Control | Eligible documents | Wins | Smallest speedup | Largest speedup |
| --- | ---: | ---: | ---: | ---: |
| full | 15/15 | 15/15 | 2.66× | 74.86× |
| previous | 15/15 | 10/15 | 0.84× | 3.67× |
| vecto | 15/15 | 15/15 | 1.13× | 77.18× |
| vecto-main | 15/15 | 15/15 | 1.23× | 77.17× |
| hawk | 0/15 | — | — | — |
| qwen-cli | 0/15 | — | — | — |
| qwen-stock | 1/15 | 1/1 | 3.40× | 3.40× |
| split-marked | 15/15 | 15/15 | 2.25× | 117.14× |

## Per-case results

Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.

### mixed-gfm

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 13.737 | 18.770 | 475.17 | 0.001 | 5.46 | 1.23 | 0/2032 | 0/223 | 61 |
| previous | 1.344 | 2.806 | 58.79 | 0.001 | 2.00 | 1.08 | 2032/2032 | 223/223 | 1 |
| incremental | 0.666 | 2.092 | 47.83 | 0.001 | 1.90 | 0.93 | 2032/2032 | 223/223 | 0 |
| vecto | 1.468 | 2.734 | 61.12 | 0.001 | 2.19 | 1.00 | 2024/2032 | 222/223 | 1 |
| vecto-main | 1.409 | 3.269 | 61.13 | 0.001 | 2.31 | 1.02 | 2024/2032 | 222/223 | 1 |
| hawk | 2.083 | 3.412 | 70.92 | 0.666 | 2.79 | 1.16 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 2.185 | 3.611 | 82.79 | 0.000 | 2.36 | 1.23 | 2030/2032 | 222/223 | — |
| qwen-stock | 1.435 | 2.881 | 46.67 | 0.000 | 2.08 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 3.204 | 4.590 | 113.25 | 0.000 | 3.06 | 1.07 | 2031/2032 | 222/223 | 0 |
| split | 1.683 | 2.870 | 61.33 | 0.000 | 1.74 | 0.75 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 120.001 | 134.697 | 4166.12 | 0.001 | 16.51 | 1.99 | — | 0/17723 | 72 |
| previous | 1.901 | 4.931 | 58.33 | 0.001 | 2.82 | 0.89 | — | 17723/17723 | 1 |
| incremental | 1.573 | 3.853 | 32.79 | 0.001 | 1.80 | 0.85 | — | 17723/17723 | 1 |
| vecto | 118.280 | 132.053 | 4015.04 | 0.001 | 16.58 | 2.01 | — | 0/17723 | 72 |
| vecto-main | 119.386 | 126.840 | 3964.62 | 0.001 | 16.26 | 2.01 | — | 0/17723 | 72 |
| hawk | 113.524 | 127.938 | 3791.67 | 6.034 | 15.74 | 1.85 | — | 0/17723 | 72 |
| qwen-cli | 172.019 | 224.365 | 6389.00 | 0.000 | 63.35 | 47.47 | — | 0/17723 | — |
| qwen-stock | 122.002 | 131.611 | 4321.46 | 0.000 | 16.28 | 2.00 | — | 0/17723 | 72 |
| split-marked | 157.628 | 169.369 | 4952.79 | 0.001 | 16.12 | 2.06 | — | 0/17723 | 72 |
| split | 37.245 | 47.541 | 1202.54 | 0.000 | 4.57 | 0.51 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 46.270 | 56.852 | 1141.13 | 0.000 | 9.32 | 1.46 | 0/83 | 0/8602 | 83 |
| previous | 1.001 | 4.485 | 47.04 | 0.001 | 2.43 | 0.99 | 83/83 | 8602/8602 | 1 |
| incremental | 1.035 | 3.455 | 50.17 | 0.001 | 1.96 | 0.98 | 83/83 | 8602/8602 | 0 |
| vecto | 47.279 | 61.162 | 1083.75 | 0.001 | 9.26 | 1.47 | 83/83 | 200/8602 | 1 |
| vecto-main | 49.483 | 57.201 | 1092.25 | 0.001 | 9.25 | 1.48 | 83/83 | 200/8602 | 1 |
| hawk | 46.033 | 53.187 | 1094.42 | 1.936 | 9.34 | 1.47 | 0/83 | 0/8602 | 83 |
| qwen-cli | 59.903 | 75.145 | 1561.00 | 0.000 | 33.77 | 23.20 | 83/83 | 200/8602 | — |
| qwen-stock | 47.590 | 52.829 | 1129.17 | 0.000 | 9.18 | 1.48 | 83/83 | 200/8602 | 1 |
| split-marked | 61.359 | 68.957 | 1509.04 | 0.000 | 9.47 | 1.52 | 83/83 | 200/8602 | 0 |
| split | 14.823 | 21.325 | 335.83 | 0.000 | 4.95 | 0.72 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 5.003 | 8.669 | 145.75 | 0.000 | 1.52 | 0.70 | — | — | 64 |
| previous | 0.094 | 0.106 | 1.13 | 0.000 | 0.76 | 0.34 | — | — | 1 |
| incremental | 0.072 | 0.081 | 1.13 | 0.000 | 0.41 | 0.03 | — | — | 0 |
| vecto | 5.067 | 9.066 | 148.33 | 0.001 | 1.54 | 0.72 | — | — | 64 |
| vecto-main | 5.165 | 8.905 | 151.42 | 0.001 | 1.58 | 0.73 | — | — | 64 |
| hawk | 5.179 | 9.025 | 150.75 | 0.217 | 1.53 | 0.71 | — | — | 64 |
| qwen-cli | 1.400 | 5.223 | 45.50 | 0.000 | 0.51 | 0.02 | — | — | — |
| qwen-stock | 5.700 | 9.351 | 169.92 | 0.000 | 1.56 | 0.71 | — | — | 64 |
| split-marked | 8.659 | 11.979 | 251.50 | 0.000 | 2.08 | 0.75 | — | — | 64 |
| split | 3.211 | 6.961 | 96.04 | 0.000 | 1.82 | 0.64 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 9.304 | 12.008 | 268.42 | 0.000 | 5.14 | 0.92 | — | — | 64 |
| previous | 0.502 | 0.883 | 13.25 | 0.000 | 1.27 | 0.59 | — | — | 1 |
| incremental | 0.139 | 0.171 | 3.58 | 0.000 | 0.65 | 0.13 | — | — | 0 |
| vecto | 9.490 | 12.016 | 273.87 | 0.001 | 5.16 | 0.93 | — | — | 64 |
| vecto-main | 9.795 | 12.433 | 287.83 | 0.001 | 5.13 | 0.95 | — | — | 64 |
| hawk | 9.391 | 12.322 | 287.79 | 0.451 | 5.16 | 0.94 | — | — | 64 |
| qwen-cli | 9.916 | 13.107 | 281.50 | 0.000 | 6.15 | 3.37 | — | — | — |
| qwen-stock | 9.651 | 11.840 | 282.75 | 0.000 | 5.17 | 0.92 | — | — | 64 |
| split-marked | 10.707 | 13.320 | 315.67 | 0.000 | 5.43 | 0.96 | — | — | 64 |
| split | 1.650 | 4.220 | 47.67 | 0.000 | 1.43 | 0.63 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.688 | 3.004 | 21.08 | 0.000 | 1.00 | 0.43 | 0/63 | — | 64 |
| previous | 0.106 | 0.114 | 0.92 | 0.000 | 0.54 | 0.41 | 63/63 | — | 1 |
| incremental | 0.055 | 0.059 | 0.87 | 0.000 | 0.23 | 0.04 | 63/63 | — | 0 |
| vecto | 0.676 | 2.923 | 19.87 | 0.000 | 0.94 | 0.40 | 63/63 | — | 1 |
| vecto-main | 0.918 | 3.196 | 28.21 | 0.000 | 0.95 | 0.41 | 63/63 | — | 1 |
| hawk | 0.756 | 3.029 | 26.54 | 0.100 | 0.77 | 0.18 | 0/63 | — | 64 |
| qwen-cli | 2.518 | 4.823 | 74.12 | 0.000 | 1.02 | 0.75 | 63/63 | — | — |
| qwen-stock | 1.283 | 3.641 | 39.33 | 0.000 | 0.92 | 0.40 | 63/63 | — | 1 |
| split-marked | 2.925 | 5.268 | 85.33 | 0.000 | 2.03 | 0.68 | 63/63 | — | 0 |
| split | 2.211 | 4.557 | 69.25 | 0.000 | 1.31 | 0.36 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 26.398 | 35.513 | 673.83 | 0.000 | 5.71 | 1.19 | 0/2132 | — | 73 |
| previous | 3.706 | 7.466 | 82.29 | 0.001 | 4.15 | 1.21 | 2074/2132 | — | 3 |
| incremental | 3.050 | 6.646 | 119.67 | 0.001 | 3.37 | 1.22 | 2130/2132 | — | 0 |
| vecto | 3.385 | 8.168 | 84.17 | 0.001 | 4.49 | 1.15 | 2067/2132 | — | 3 |
| vecto-main | 3.810 | 6.456 | 81.00 | 0.001 | 4.52 | 1.14 | 2067/2132 | — | 3 |
| hawk | 3.953 | 6.463 | 93.08 | 1.365 | 4.61 | 1.17 | 1989/2132 | — | 2 |
| qwen-cli | 3.584 | 5.780 | 89.33 | 0.000 | 4.88 | 1.87 | 2072/2132 | — | — |
| qwen-stock | 3.931 | 6.242 | 77.54 | 0.000 | 4.36 | 1.47 | 2072/2132 | — | 3 |
| split-marked | 7.534 | 10.637 | 136.33 | 0.000 | 5.16 | 1.26 | 2072/2132 | — | 2 |
| split | 4.062 | 6.516 | 100.96 | 0.000 | 4.62 | 0.89 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.009 | 9.035 | 222.00 | 0.001 | 4.57 | 0.85 | 0/2526 | — | 52 |
| previous | 0.133 | 0.176 | 8.08 | 0.000 | 0.38 | 0.06 | 2526/2526 | — | 0 |
| incremental | 0.129 | 0.244 | 3.08 | 0.000 | 0.51 | 0.08 | 2526/2526 | — | 0 |
| vecto | 0.419 | 1.058 | 16.21 | 0.000 | 1.79 | 0.78 | 2526/2526 | — | 1 |
| vecto-main | 0.401 | 0.740 | 13.75 | 0.000 | 1.89 | 0.79 | 2526/2526 | — | 1 |
| hawk | 0.752 | 2.942 | 34.13 | 0.368 | 1.78 | 0.96 | 2425/2526 | — | 2 |
| qwen-cli | 1.078 | 3.221 | 49.79 | 0.000 | 1.53 | 0.86 | 2526/2526 | — | — |
| qwen-stock | 0.904 | 3.115 | 41.75 | 0.000 | 1.72 | 0.94 | 2526/2526 | — | 1 |
| split-marked | 2.198 | 4.354 | 85.38 | 0.000 | 2.57 | 0.87 | 2526/2526 | — | 0 |
| split | 1.358 | 3.615 | 45.58 | 0.000 | 1.46 | 0.65 | — | — | — |

### cue-review

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 12.336 | 13.926 | 289.54 | 0.001 | 6.06 | 1.54 | — | — | 79 |
| previous | 0.766 | 3.029 | 37.71 | 0.001 | 2.77 | 1.50 | — | — | 2 |
| incremental | 0.770 | 2.921 | 33.96 | 0.000 | 1.97 | 0.98 | — | — | 0 |
| vecto | 12.612 | 14.909 | 306.21 | 0.001 | 6.06 | 1.56 | — | — | 79 |
| vecto-main | 12.771 | 15.175 | 329.21 | 0.001 | 6.05 | 1.57 | — | — | 79 |
| hawk | 11.930 | 13.732 | 282.33 | 0.548 | 6.05 | 1.56 | — | — | 79 |
| qwen-cli | 13.343 | 16.505 | 344.79 | 0.000 | 6.52 | 3.19 | — | — | — |
| qwen-stock | 13.218 | 15.097 | 313.25 | 0.001 | 6.12 | 1.55 | — | — | 79 |
| split-marked | 14.090 | 16.216 | 339.83 | 0.000 | 6.11 | 1.60 | — | — | 79 |
| split | 2.431 | 4.612 | 55.83 | 0.000 | 2.12 | 0.67 | — | — | — |

### last-bus

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 2.467 | 5.183 | 60.42 | 0.000 | 4.27 | 1.84 | 0/201 | — | 107 |
| previous | 0.977 | 2.675 | 36.54 | 0.001 | 2.10 | 0.99 | 201/201 | — | 7 |
| incremental | 0.921 | 2.602 | 36.04 | 0.000 | 1.97 | 0.95 | 201/201 | — | 0 |
| vecto | 1.473 | 3.183 | 38.38 | 0.001 | 3.09 | 1.54 | 190/201 | — | 25 |
| vecto-main | 1.351 | 3.378 | 33.46 | 0.001 | 3.22 | 1.58 | 190/201 | — | 25 |
| hawk | 2.433 | 4.880 | 63.67 | 0.109 | 3.62 | 1.38 | 44/201 | — | 81 |
| qwen-cli | 1.389 | 3.258 | 32.83 | 0.000 | 3.13 | 1.71 | 197/201 | — | — |
| qwen-stock | 1.224 | 3.015 | 28.50 | 0.000 | 3.00 | 1.55 | 197/201 | — | 25 |
| split-marked | 2.359 | 4.822 | 57.75 | 0.000 | 3.90 | 1.62 | 198/201 | — | 24 |
| split | 1.263 | 3.284 | 30.08 | 0.000 | 2.79 | 1.33 | — | — | — |

### transfer-guide

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 10.656 | 18.340 | 269.58 | 0.000 | 5.13 | 0.90 | 0/2271 | — | 94 |
| previous | 3.390 | 7.021 | 227.50 | 0.001 | 3.18 | 0.91 | 1971/2271 | — | 12 |
| incremental | 2.938 | 6.979 | 148.29 | 0.001 | 2.78 | 0.97 | 2263/2271 | — | 2 |
| vecto | 12.110 | 17.971 | 267.50 | 0.001 | 5.15 | 0.92 | 0/2271 | — | 94 |
| vecto-main | 11.235 | 14.614 | 239.13 | 0.001 | 5.16 | 0.92 | 0/2271 | — | 94 |
| hawk | 1.684 | 3.631 | 34.50 | 0.381 | 2.55 | 0.91 | 2091/2271 | — | 4 |
| qwen-cli | 13.025 | 16.544 | 273.17 | 0.000 | 6.01 | 3.52 | 0/2271 | — | — |
| qwen-stock | 10.427 | 20.337 | 209.50 | 0.000 | 5.14 | 0.91 | 0/2271 | — | 94 |
| split-marked | 14.578 | 19.624 | 298.46 | 0.000 | 5.15 | 0.98 | 0/2271 | — | 94 |
| split | 4.237 | 8.370 | 81.00 | 0.000 | 4.96 | 0.73 | — | — | — |

### departure-board

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 53.687 | 70.080 | 1086.04 | 0.001 | 8.70 | 1.38 | 0/102 | 0/13270 | 103 |
| previous | 1.921 | 7.273 | 52.37 | 0.001 | 3.20 | 1.21 | 102/102 | 13270/13270 | 1 |
| incremental | 1.140 | 3.751 | 25.67 | 0.001 | 2.24 | 1.07 | 102/102 | 13270/13270 | 0 |
| vecto | 53.868 | 69.436 | 1089.88 | 0.001 | 8.64 | 1.39 | 0/102 | 0/13270 | 103 |
| vecto-main | 53.009 | 67.781 | 1133.50 | 0.001 | 8.68 | 1.40 | 0/102 | 0/13270 | 103 |
| hawk | 52.249 | 61.093 | 1173.75 | 1.774 | 8.98 | 1.38 | 0/102 | 0/13270 | 103 |
| qwen-cli | 75.899 | 101.166 | 1634.04 | 0.001 | 36.38 | 29.26 | 102/102 | 0/13270 | — |
| qwen-stock | 53.356 | 62.911 | 1140.29 | 0.000 | 8.68 | 1.39 | 102/102 | 0/13270 | 1 |
| split-marked | 70.314 | 80.840 | 1411.25 | 0.000 | 9.33 | 1.54 | 102/102 | 0/13270 | 0 |
| split | 16.293 | 23.456 | 322.83 | 0.000 | 4.52 | 0.62 | — | — | — |

### dispatch-log

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.038 | 11.559 | 193.50 | 0.000 | 3.94 | 0.84 | 0/1932 | — | 63 |
| previous | 0.150 | 0.332 | 9.96 | 0.000 | 1.35 | 0.66 | 1932/1932 | — | 1 |
| incremental | 0.122 | 0.234 | 4.17 | 0.000 | 0.32 | 0.09 | 1932/1932 | — | 0 |
| vecto | 0.408 | 1.055 | 16.04 | 0.000 | 1.55 | 0.77 | 1932/1932 | — | 3 |
| vecto-main | 0.453 | 1.236 | 19.04 | 0.000 | 1.92 | 0.78 | 1932/1932 | — | 3 |
| hawk | 0.823 | 2.291 | 28.25 | 0.329 | 1.80 | 0.96 | 1812/1932 | — | 5 |
| qwen-cli | 1.103 | 4.970 | 32.83 | 0.000 | 1.52 | 0.86 | 1932/1932 | — | — |
| qwen-stock | 0.992 | 3.864 | 28.67 | 0.000 | 1.59 | 0.93 | 1932/1932 | — | 3 |
| split-marked | 1.801 | 6.468 | 54.13 | 0.000 | 2.44 | 0.85 | 1932/1932 | — | 2 |
| split | 1.100 | 4.636 | 34.71 | 0.000 | 1.54 | 0.65 | — | — | — |

### display-preview

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.244 | 4.885 | 37.42 | 0.000 | 2.37 | 0.77 | 0/218 | — | 71 |
| previous | 0.217 | 0.333 | 7.92 | 0.000 | 1.60 | 0.70 | 218/218 | — | 1 |
| incremental | 0.242 | 0.394 | 6.88 | 0.000 | 0.65 | 0.45 | 218/218 | — | 0 |
| vecto | 0.439 | 0.892 | 18.00 | 0.000 | 1.42 | 0.73 | 218/218 | — | 1 |
| vecto-main | 0.431 | 0.876 | 9.58 | 0.000 | 1.44 | 0.74 | 218/218 | — | 1 |
| hawk | 1.151 | 4.668 | 36.96 | 0.096 | 2.19 | 0.78 | 78/218 | — | 32 |
| qwen-cli | 1.446 | 5.108 | 47.00 | 0.000 | 1.49 | 0.97 | 218/218 | — | — |
| qwen-stock | 0.895 | 3.068 | 30.08 | 0.000 | 1.58 | 0.73 | 218/218 | — | 1 |
| split-marked | 1.771 | 5.185 | 57.63 | 0.000 | 2.15 | 0.79 | 218/218 | — | 0 |
| split | 1.240 | 4.869 | 33.67 | 0.000 | 1.77 | 0.67 | — | — | — |

### inspections

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 32.929 | 55.627 | 290.88 | 0.001 | 5.28 | 0.98 | 0/1 | — | 217 |
| previous | 2.887 | 7.120 | 40.54 | 0.001 | 3.07 | 0.91 | 1/1 | — | 5 |
| incremental | 2.984 | 6.364 | 47.25 | 0.001 | 2.82 | 0.93 | 1/1 | — | 5 |
| vecto | 36.504 | 47.078 | 343.08 | 0.001 | 5.36 | 0.99 | 0/1 | — | 217 |
| vecto-main | 36.349 | 55.966 | 348.87 | 0.001 | 5.46 | 1.01 | 0/1 | — | 217 |
| hawk | 32.509 | 50.671 | 364.96 | 0.540 | 5.35 | 0.98 | 0/1 | — | 217 |
| qwen-cli | 36.488 | 41.017 | 362.21 | 0.001 | 12.37 | 7.22 | 0/1 | — | — |
| qwen-stock | 33.184 | 40.550 | 331.88 | 0.001 | 5.35 | 0.98 | 0/1 | — | 217 |
| split-marked | 53.789 | 94.090 | 525.04 | 0.000 | 5.38 | 0.99 | 0/1 | — | 217 |
| split | 23.349 | 33.447 | 220.42 | 0.000 | 5.07 | 0.74 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
