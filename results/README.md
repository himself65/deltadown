# Incremental Marked benchmark

Node v26.15.1 on Apple M5 Max, darwin arm64. Stock Marked 18.1.2, 20 measured streams per case and implementation. All input is synthetic. See the [method and limits](../BENCHMARK.md) before comparing different output contracts.

## Matched full-token comparisons

Times are median cumulative milliseconds for all writes in a stream. The multiplier is the median per-round baseline time divided by incremental time. Previous is [the initial TypeScript build](https://github.com/himself65/marked-incremental/commit/73d1f4b445b95cd5093ba48d54511357083e37b4). Above 1× favors incremental. Wins count rounds with a lower incremental wall time.

### Original workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 4892 | 61 | 0.905 | 0.913 | 10.122 | 0.814 | 0.928 | 0.99× | 11.20× | 0.91× | 1.03× | 11/20 |
| table-500 | 29034 | 72 | 1.136 | 2.408 | 63.257 | 62.420 | 57.599 | 2.62× | 64.18× | 60.43× | 61.63× | 20/20 |
| table-random-200 | 12149 | 83 | 1.246 | 2.791 | 51.193 | 55.912 | 53.026 | 2.20× | 42.98× | 43.81× | 43.04× | 20/20 |
| plain-long | 11896 | 64 | 0.099 | 0.093 | 6.062 | 6.058 | 6.059 | 0.97× | 62.03× | 60.97× | 60.79× | 20/20 |
| rich-long | 5675 | 64 | 0.718 | 0.768 | 13.681 | 14.331 | 14.427 | 0.98× | 17.76× | 17.43× | 18.51× | 20/20 |
| fence-long | 11212 | 64 | 0.122 | 0.119 | 0.836 | 0.814 | 1.153 | 0.99× | 6.63× | 6.97× | 9.21× | 20/20 |
| late-defs | 5430 | 73 | 2.863 | 3.028 | 22.621 | 3.572 | 3.248 | 1.04× | 7.81× | 1.11× | 1.04× | 11/20 |
| short-paragraphs | 6943 | 52 | 0.102 | 0.112 | 4.551 | 0.309 | 0.314 | 1.01× | 43.98× | 2.90× | 2.91× | 20/20 |

### Additional independently written workloads

| Input | Bytes | Writes | Incremental | Previous | Full | Vecto PR | Vecto main | vs previous | vs full | vs PR | vs main | Wins vs main |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| cue-review | 6355 | 79 | 0.506 | 7.959 | 7.774 | 7.904 | 8.232 | 16.09× | 16.40× | 16.26× | 16.44× | 20/20 |
| last-bus | 324 | 107 | 0.874 | 0.832 | 1.403 | 0.755 | 0.779 | 0.91× | 1.64× | 0.85× | 0.85× | 4/20 |
| transfer-guide | 2953 | 94 | 1.535 | 1.506 | 5.952 | 6.221 | 6.142 | 1.01× | 3.84× | 4.02× | 4.01× | 20/20 |
| departure-board | 14087 | 103 | 1.113 | 1.522 | 34.038 | 34.141 | 34.092 | 1.35× | 30.65× | 30.44× | 30.63× | 20/20 |
| dispatch-log | 8472 | 63 | 0.137 | 0.130 | 4.426 | 0.283 | 0.290 | 0.96× | 31.82× | 2.09× | 2.14× | 20/20 |
| display-preview | 8894 | 71 | 0.179 | 0.370 | 0.784 | 0.297 | 0.299 | 2.10× | 4.37× | 1.63× | 1.67× | 20/20 |

## Full HTML through parse()

The hook receives each full prefix and returns the same HTML as stock Marked. The timer includes computing the UTF-8 byte length of the entire result. Each arm ran 12 measured rounds. These timings use natural garbage collection and a separate process from the token benchmark.

| Input | Verified prefixes | Stock ms | Previous ms | Current ms | vs stock | vs previous | Wins vs stock | Wins vs previous | Current p95 µs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 6.412 | 0.962 | 0.761 | 8.63× | 1.30× | 12/12 | 12/12 | 18.75 |
| table-500 | 72 | 93.367 | 17.047 | 4.415 | 21.28× | 3.91× | 12/12 | 12/12 | 99.92 |
| table-random-200 | 83 | 46.057 | 8.369 | 2.349 | 19.73× | 3.55× | 12/12 | 12/12 | 44.00 |
| plain-long | 64 | 5.025 | 0.282 | 0.280 | 17.92× | 1.01× | 12/12 | 6/12 | 7.21 |
| rich-long | 64 | 8.334 | 0.967 | 0.588 | 14.14× | 1.65× | 12/12 | 12/12 | 12.92 |
| fence-long | 64 | 1.312 | 1.013 | 0.335 | 4.01× | 3.07× | 12/12 | 12/12 | 7.08 |
| late-defs | 73 | 12.674 | 2.022 | 1.732 | 7.25× | 1.18× | 12/12 | 11/12 | 23.46 |
| short-paragraphs | 52 | 3.452 | 0.263 | 0.212 | 16.11× | 1.20× | 12/12 | 12/12 | 6.29 |
| cue-review | 79 | 6.649 | 6.887 | 0.541 | 12.53× | 12.82× | 12/12 | 12/12 | 12.17 |
| last-bus | 107 | 0.840 | 0.470 | 0.475 | 1.74× | 0.99× | 12/12 | 2/12 | 16.00 |
| transfer-guide | 94 | 6.238 | 1.822 | 1.626 | 3.85× | 1.14× | 12/12 | 12/12 | 123.71 |
| departure-board | 103 | 40.068 | 7.623 | 2.572 | 15.70× | 3.05× | 12/12 | 12/12 | 40.25 |
| dispatch-log | 63 | 4.135 | 0.325 | 0.258 | 16.00× | 1.27× | 12/12 | 11/12 | 6.71 |
| display-preview | 71 | 0.909 | 0.669 | 0.268 | 3.34× | 2.45× | 12/12 | 12/12 | 7.04 |

[Raw HTML timings](html.json) · [HTML metrics](html-summary.json)

## Prefix agreement and reuse

Full checks include the array metadata. Payload compares only array elements. Links compares the link dictionary. End compares the final payload after an explicit close where available. Raw split checks use a fresh splitter as their own reference.

| Arm | Full checks | Payload | Links | End payload | Full inputs | Lexer units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1050/1050 | 1050/1050 | 1050/1050 | 14/14 | 1050 | 4818923 |
| previous | 1050/1050 | 1050/1050 | 1050/1050 | 14/14 | 106 | 479663 |
| incremental | 1050/1050 | 1050/1050 | 1050/1050 | 14/14 | 33 | 169827 |
| vecto | 1050/1050 | 1050/1050 | 1050/1050 | 14/14 | 512 | 3867570 |
| vecto-main | 1050/1050 | 1050/1050 | 1050/1050 | 14/14 | 512 | 3867570 |
| hawk | 0/1050 | 984/1050 | 0/1050 | 14/14 | 657 | 3956573 |
| qwen-cli | 0/1050 | 946/1050 | 0/1050 | 12/14 | — | — |
| qwen-stock | 96/1050 | 948/1050 | 96/1050 | 13/14 | 410 | 3862539 |
| split-marked | 1050/1050 | 1050/1050 | 1050/1050 | 14/14 | 401 | 3848752 |
| split | — | 1050/1050 raw | — | — | — | — |

For incremental, the numerator is the number of identical object references on consecutive writes. The denominator counts deeply equal reference blocks or rows at the same position. Inline identity is measured within changing paragraphs at the same array position. Spaces are excluded. Full inputs count writes that sent the entire raw or newline-normalized prefix to Marked. Lexer units include direct inline suffixes and table-cell calls, table recognition probes and block inputs for this library. Conservative fallback is a subset of those writes.

| Input | Blocks | Rows | Inline spans | Full inputs | Fallback | Table updates | Literal updates | Plain groups | Inline calls | Inline units | Table probe units | Lexer units | Full units |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 2032/2032 | 223/223 | 8/112 | 1 | 0 | 2 | 0 | 0 | 4 | 352 | 185 | 7818 | 151622 |
| table-500 | — | 17723/17723 | — | 1 | 0 | 71 | 0 | 0 | 81 | 582 | 30838 | 31823 | 1059714 |
| table-random-200 | 83/83 | 8602/8602 | — | 1 | 0 | 80 | 0 | 0 | 78 | 617 | 14738 | 15794 | 537594 |
| plain-long | — | — | — | 1 | 0 | 0 | 63 | 0 | 0 | 0 | 0 | 185 | 386592 |
| rich-long | — | — | 12120/12126 | 1 | 0 | 0 | 0 | 0 | 63 | 6641 | 0 | 6729 | 184406 |
| fence-long | 63/63 | — | — | 1 | 0 | 0 | 62 | 0 | 0 | 0 | 0 | 11368 | 364360 |
| late-defs | 2074/2132 | — | — | 3 | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 20613 | 208029 |
| short-paragraphs | 2526/2526 | — | — | 0 | 0 | 0 | 0 | 52 | 0 | 0 | 0 | 0 | 183964 |
| cue-review | — | — | 7364/7368 | 2 | 0 | 0 | 0 | 0 | 77 | 9645 | 0 | 9932 | 244965 |
| last-bus | 201/201 | — | 46/48 | 7 | 0 | 0 | 9 | 0 | 23 | 485 | 0 | 5155 | 16476 |
| transfer-guide | 1971/2271 | — | 0/73 | 12 | 12 | 0 | 0 | 0 | 0 | 0 | 0 | 27718 | 142347 |
| departure-board | 102/102 | 13270/13270 | — | 1 | 0 | 102 | 0 | 0 | 560 | 6071 | 16718 | 23238 | 745981 |
| dispatch-log | 1932/1932 | — | 0/1 | 1 | 0 | 0 | 17 | 44 | 0 | 0 | 0 | 275 | 252964 |
| display-preview | 218/218 | — | — | 1 | 0 | 0 | 68 | 0 | 0 | 0 | 0 | 9179 | 339909 |

## Per-case results

Wall and process CPU are medians per entire stream. P95 is the pooled 95th percentile per write. Close is separate and includes timing overhead. Heap values show the sampled peak and post-GC retention in a separate cold run, in MiB above the empty stream. Missing metadata and different outputs are not interchangeable with the complete token contract.

### mixed-gfm

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 10.122 | 12.283 | 326.04 | 0.000 | 5.42 | 1.21 | 0/2032 | 0/223 | 61 |
| previous | 0.913 | 2.301 | 32.63 | 0.000 | 2.23 | 1.06 | 2032/2032 | 223/223 | 1 |
| incremental | 0.905 | 2.357 | 30.71 | 0.000 | 2.07 | 1.07 | 2032/2032 | 223/223 | 1 |
| vecto | 0.814 | 2.126 | 28.67 | 0.000 | 2.19 | 1.00 | 2024/2032 | 222/223 | 1 |
| vecto-main | 0.928 | 2.056 | 32.79 | 0.000 | 2.35 | 1.02 | 2024/2032 | 222/223 | 1 |
| hawk | 1.458 | 2.607 | 40.37 | 0.528 | 2.74 | 1.16 | 1911/2032 | 210/223 | 2 |
| qwen-cli | 1.492 | 2.933 | 47.21 | 0.000 | 2.26 | 1.23 | 2030/2032 | 222/223 | — |
| qwen-stock | 1.100 | 2.406 | 31.00 | 0.000 | 2.09 | 1.10 | 2030/2032 | 222/223 | 1 |
| split-marked | 2.284 | 3.625 | 59.54 | 0.000 | 3.07 | 1.08 | 2031/2032 | 222/223 | 0 |
| split | 1.344 | 2.612 | 35.33 | 0.000 | 1.70 | 0.76 | — | — | — |

### table-500

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 63.257 | 70.462 | 2344.96 | 0.001 | 16.60 | 2.00 | — | 0/17723 | 72 |
| previous | 2.408 | 9.361 | 97.04 | 0.001 | 4.85 | 1.97 | — | 17723/17723 | 1 |
| incremental | 1.136 | 4.395 | 42.67 | 0.000 | 2.67 | 0.88 | — | 17723/17723 | 1 |
| vecto | 62.420 | 70.828 | 2453.83 | 0.001 | 16.61 | 2.01 | — | 0/17723 | 72 |
| vecto-main | 57.599 | 65.450 | 2636.08 | 0.001 | 16.58 | 2.02 | — | 0/17723 | 72 |
| hawk | 62.991 | 68.849 | 2623.63 | 2.887 | 16.37 | 1.77 | — | 0/17723 | 72 |
| qwen-cli | 93.376 | 124.989 | 3907.00 | 0.000 | 63.20 | 47.48 | — | 0/17723 | — |
| qwen-stock | 63.789 | 71.691 | 2618.08 | 0.001 | 16.61 | 2.01 | — | 0/17723 | 72 |
| split-marked | 79.263 | 87.971 | 3190.63 | 0.000 | 17.10 | 2.06 | — | 0/17723 | 72 |
| split | 19.053 | 25.848 | 710.33 | 0.000 | 4.65 | 0.51 | — | — | — |

### table-random-200

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 51.193 | 57.082 | 1325.21 | 0.001 | 9.34 | 1.46 | 0/83 | 0/8602 | 83 |
| previous | 2.791 | 8.291 | 72.54 | 0.001 | 4.18 | 1.43 | 83/83 | 8602/8602 | 1 |
| incremental | 1.246 | 4.636 | 46.71 | 0.001 | 2.78 | 0.98 | 83/83 | 8602/8602 | 1 |
| vecto | 55.912 | 58.447 | 1518.00 | 0.001 | 9.35 | 1.48 | 83/83 | 200/8602 | 1 |
| vecto-main | 53.026 | 56.859 | 1326.08 | 0.001 | 9.36 | 1.49 | 83/83 | 200/8602 | 1 |
| hawk | 50.518 | 56.061 | 1376.83 | 2.090 | 9.28 | 1.47 | 0/83 | 0/8602 | 83 |
| qwen-cli | 72.671 | 93.880 | 2584.37 | 0.001 | 33.57 | 23.21 | 83/83 | 200/8602 | — |
| qwen-stock | 50.259 | 56.742 | 1407.62 | 0.001 | 9.23 | 1.48 | 83/83 | 200/8602 | 1 |
| split-marked | 69.539 | 74.287 | 1790.87 | 0.000 | 9.37 | 1.52 | 83/83 | 200/8602 | 0 |
| split | 16.901 | 22.609 | 400.00 | 0.000 | 4.93 | 0.72 | — | — | — |

### plain-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 6.062 | 10.538 | 178.62 | 0.001 | 1.53 | 0.71 | — | — | 64 |
| previous | 0.093 | 0.105 | 1.17 | 0.000 | 0.49 | 0.34 | — | — | 1 |
| incremental | 0.099 | 0.112 | 1.29 | 0.000 | 0.68 | 0.34 | — | — | 1 |
| vecto | 6.058 | 10.540 | 176.08 | 0.001 | 1.54 | 0.72 | — | — | 64 |
| vecto-main | 6.059 | 10.588 | 178.50 | 0.001 | 1.58 | 0.73 | — | — | 64 |
| hawk | 6.051 | 10.585 | 179.75 | 0.276 | 1.36 | 0.52 | — | — | 64 |
| qwen-cli | 1.785 | 6.299 | 53.00 | 0.001 | 0.48 | 0.02 | — | — | — |
| qwen-stock | 6.907 | 11.448 | 200.96 | 0.001 | 1.57 | 0.72 | — | — | 64 |
| split-marked | 9.823 | 14.255 | 289.75 | 0.000 | 2.09 | 0.76 | — | — | 64 |
| split | 3.966 | 8.668 | 114.71 | 0.000 | 1.83 | 0.65 | — | — | — |

### rich-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 13.681 | 16.707 | 407.17 | 0.001 | 5.15 | 0.92 | — | — | 64 |
| previous | 0.768 | 2.421 | 25.92 | 0.001 | 1.65 | 0.57 | — | — | 1 |
| incremental | 0.718 | 1.925 | 22.29 | 0.001 | 1.55 | 0.59 | — | — | 1 |
| vecto | 14.331 | 17.272 | 429.25 | 0.001 | 5.17 | 0.94 | — | — | 64 |
| vecto-main | 14.427 | 17.306 | 436.46 | 0.001 | 5.20 | 0.95 | — | — | 64 |
| hawk | 15.441 | 17.873 | 460.96 | 0.618 | 5.17 | 0.93 | — | — | 64 |
| qwen-cli | 16.080 | 19.850 | 493.79 | 0.001 | 6.19 | 3.33 | — | — | — |
| qwen-stock | 14.595 | 17.358 | 447.25 | 0.001 | 5.18 | 0.93 | — | — | 64 |
| split-marked | 16.556 | 19.775 | 523.92 | 0.000 | 5.12 | 0.97 | — | — | 64 |
| split | 2.414 | 5.650 | 70.25 | 0.000 | 1.46 | 0.64 | — | — | — |

### fence-long

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.836 | 3.619 | 23.17 | 0.000 | 1.01 | 0.43 | 0/63 | — | 64 |
| previous | 0.119 | 0.233 | 1.00 | 0.000 | 0.54 | 0.41 | 63/63 | — | 1 |
| incremental | 0.122 | 0.266 | 4.75 | 0.000 | 0.55 | 0.41 | 63/63 | — | 1 |
| vecto | 0.814 | 3.566 | 23.92 | 0.001 | 0.94 | 0.41 | 63/63 | — | 1 |
| vecto-main | 1.153 | 3.875 | 34.75 | 0.001 | 0.96 | 0.42 | 63/63 | — | 1 |
| hawk | 0.934 | 3.726 | 32.62 | 0.123 | 1.02 | 0.43 | 0/63 | — | 64 |
| qwen-cli | 3.121 | 5.911 | 98.54 | 0.000 | 1.02 | 0.76 | 63/63 | — | — |
| qwen-stock | 1.587 | 4.293 | 47.92 | 0.000 | 0.93 | 0.40 | 63/63 | — | 1 |
| split-marked | 3.726 | 6.338 | 110.12 | 0.000 | 2.04 | 0.69 | 63/63 | — | 0 |
| split | 2.785 | 5.550 | 87.96 | 0.000 | 1.31 | 0.37 | — | — | — |

### late-defs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 22.621 | 28.143 | 584.92 | 0.000 | 5.50 | 1.22 | 0/2132 | — | 73 |
| previous | 3.028 | 5.389 | 70.83 | 0.001 | 4.81 | 1.24 | 2074/2132 | — | 3 |
| incremental | 2.863 | 5.335 | 82.17 | 0.001 | 4.67 | 1.24 | 2074/2132 | — | 3 |
| vecto | 3.572 | 5.964 | 94.75 | 0.001 | 4.35 | 1.16 | 2067/2132 | — | 3 |
| vecto-main | 3.248 | 5.788 | 84.67 | 0.001 | 4.60 | 1.18 | 2067/2132 | — | 3 |
| hawk | 3.247 | 5.681 | 105.79 | 1.282 | 4.52 | 1.12 | 1989/2132 | — | 2 |
| qwen-cli | 4.078 | 6.377 | 122.50 | 0.000 | 4.88 | 1.88 | 2072/2132 | — | — |
| qwen-stock | 3.306 | 5.645 | 90.79 | 0.000 | 4.33 | 1.21 | 2072/2132 | — | 3 |
| split-marked | 7.116 | 13.398 | 190.83 | 0.000 | 5.25 | 1.26 | 2072/2132 | — | 2 |
| split | 3.732 | 6.681 | 94.79 | 0.000 | 4.84 | 0.88 | — | — | — |

### short-paragraphs

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 4.551 | 7.171 | 165.58 | 0.000 | 4.58 | 0.86 | 0/2526 | — | 52 |
| previous | 0.112 | 0.195 | 3.29 | 0.000 | 0.41 | 0.06 | 2526/2526 | — | 0 |
| incremental | 0.102 | 0.146 | 3.38 | 0.000 | 0.49 | 0.07 | 2526/2526 | — | 0 |
| vecto | 0.309 | 0.593 | 10.46 | 0.000 | 1.47 | 0.79 | 2526/2526 | — | 1 |
| vecto-main | 0.314 | 0.550 | 8.50 | 0.000 | 1.74 | 0.80 | 2526/2526 | — | 1 |
| hawk | 0.509 | 2.329 | 15.67 | 0.300 | 1.62 | 0.79 | 2425/2526 | — | 2 |
| qwen-cli | 0.811 | 2.620 | 21.96 | 0.000 | 1.53 | 0.87 | 2526/2526 | — | — |
| qwen-stock | 0.625 | 2.455 | 17.71 | 0.000 | 1.59 | 0.95 | 2526/2526 | — | 1 |
| split-marked | 1.597 | 3.522 | 49.25 | 0.000 | 2.58 | 0.88 | 2526/2526 | — | 0 |
| split | 1.074 | 2.942 | 32.54 | 0.000 | 1.46 | 0.66 | — | — | — |

### cue-review

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 7.774 | 9.389 | 179.04 | 0.000 | 6.11 | 1.55 | — | — | 79 |
| previous | 7.959 | 9.774 | 193.54 | 0.001 | 6.20 | 1.63 | — | — | 75 |
| incremental | 0.506 | 2.166 | 22.50 | 0.000 | 2.78 | 1.50 | — | — | 2 |
| vecto | 7.904 | 9.619 | 200.58 | 0.001 | 6.09 | 1.57 | — | — | 79 |
| vecto-main | 8.232 | 9.893 | 192.42 | 0.001 | 6.10 | 1.58 | — | — | 79 |
| hawk | 8.011 | 9.623 | 180.58 | 0.358 | 6.08 | 1.56 | — | — | 79 |
| qwen-cli | 8.383 | 10.855 | 203.46 | 0.000 | 6.56 | 3.19 | — | — | — |
| qwen-stock | 7.949 | 9.641 | 180.25 | 0.000 | 6.12 | 1.56 | — | — | 79 |
| split-marked | 9.654 | 11.412 | 225.33 | 0.000 | 6.13 | 1.60 | — | — | 79 |
| split | 1.742 | 3.417 | 40.50 | 0.000 | 2.12 | 0.68 | — | — | — |

### last-bus

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 1.403 | 2.692 | 25.67 | 0.000 | 4.30 | 1.84 | 0/201 | — | 107 |
| previous | 0.832 | 2.042 | 24.50 | 0.000 | 2.38 | 1.06 | 201/201 | — | 7 |
| incremental | 0.874 | 2.112 | 26.29 | 0.000 | 2.39 | 1.07 | 201/201 | — | 7 |
| vecto | 0.755 | 1.969 | 17.87 | 0.000 | 3.12 | 1.57 | 190/201 | — | 25 |
| vecto-main | 0.779 | 2.037 | 18.67 | 0.000 | 3.23 | 1.59 | 190/201 | — | 25 |
| hawk | 1.431 | 2.830 | 24.92 | 0.077 | 4.00 | 1.73 | 44/201 | — | 81 |
| qwen-cli | 0.871 | 2.122 | 17.50 | 0.000 | 3.13 | 1.72 | 197/201 | — | — |
| qwen-stock | 0.698 | 2.221 | 15.29 | 0.000 | 3.01 | 1.56 | 197/201 | — | 25 |
| split-marked | 1.364 | 2.642 | 28.37 | 0.000 | 3.91 | 1.62 | 198/201 | — | 24 |
| split | 0.704 | 2.005 | 15.13 | 0.000 | 2.79 | 1.33 | — | — | — |

### transfer-guide

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 5.952 | 7.572 | 119.17 | 0.000 | 5.14 | 0.91 | 0/2271 | — | 94 |
| previous | 1.506 | 2.888 | 114.75 | 0.000 | 3.21 | 0.92 | 1971/2271 | — | 12 |
| incremental | 1.535 | 2.915 | 113.58 | 0.000 | 3.21 | 0.92 | 1971/2271 | — | 12 |
| vecto | 6.221 | 8.147 | 123.50 | 0.000 | 5.16 | 0.92 | 0/2271 | — | 94 |
| vecto-main | 6.142 | 7.545 | 124.58 | 0.000 | 5.16 | 0.93 | 0/2271 | — | 94 |
| hawk | 0.907 | 2.223 | 16.29 | 0.220 | 2.46 | 0.82 | 2091/2271 | — | 4 |
| qwen-cli | 7.601 | 10.002 | 155.00 | 0.000 | 6.00 | 3.53 | 0/2271 | — | — |
| qwen-stock | 5.791 | 7.389 | 124.00 | 0.000 | 5.24 | 0.92 | 0/2271 | — | 94 |
| split-marked | 8.265 | 10.505 | 168.79 | 0.000 | 5.14 | 0.98 | 0/2271 | — | 94 |
| split | 2.353 | 4.218 | 45.21 | 0.000 | 4.96 | 0.73 | — | — | — |

### departure-board

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 34.038 | 38.910 | 621.08 | 0.000 | 8.62 | 1.39 | 0/102 | 0/13270 | 103 |
| previous | 1.522 | 4.591 | 32.79 | 0.000 | 4.03 | 1.35 | 102/102 | 13270/13270 | 1 |
| incremental | 1.113 | 5.053 | 30.87 | 0.000 | 3.22 | 1.19 | 102/102 | 13270/13270 | 1 |
| vecto | 34.141 | 39.670 | 618.21 | 0.001 | 8.68 | 1.40 | 0/102 | 0/13270 | 103 |
| vecto-main | 34.092 | 39.200 | 619.71 | 0.001 | 8.70 | 1.40 | 0/102 | 0/13270 | 103 |
| hawk | 34.213 | 40.096 | 621.42 | 1.177 | 8.74 | 1.17 | 0/102 | 0/13270 | 103 |
| qwen-cli | 51.886 | 71.445 | 878.04 | 0.000 | 35.94 | 29.27 | 102/102 | 0/13270 | — |
| qwen-stock | 35.333 | 40.694 | 662.00 | 0.000 | 8.63 | 1.40 | 102/102 | 0/13270 | 1 |
| split-marked | 44.238 | 49.406 | 800.71 | 0.000 | 9.40 | 1.54 | 102/102 | 0/13270 | 0 |
| split | 10.145 | 14.902 | 181.21 | 0.000 | 4.54 | 0.62 | — | — | — |

### dispatch-log

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 4.426 | 8.297 | 138.25 | 0.000 | 3.94 | 0.85 | 0/1932 | — | 63 |
| previous | 0.130 | 0.135 | 4.71 | 0.000 | 1.18 | 0.66 | 1932/1932 | — | 1 |
| incremental | 0.137 | 0.144 | 5.04 | 0.000 | 1.18 | 0.66 | 1932/1932 | — | 1 |
| vecto | 0.283 | 0.291 | 9.87 | 0.000 | 1.47 | 0.78 | 1932/1932 | — | 3 |
| vecto-main | 0.290 | 0.308 | 10.13 | 0.000 | 1.65 | 0.79 | 1932/1932 | — | 3 |
| hawk | 0.551 | 0.740 | 14.33 | 0.230 | 1.81 | 0.96 | 1812/1932 | — | 5 |
| qwen-cli | 0.769 | 1.260 | 20.96 | 0.000 | 1.52 | 0.87 | 1932/1932 | — | — |
| qwen-stock | 0.701 | 1.277 | 19.04 | 0.000 | 1.89 | 0.95 | 1932/1932 | — | 3 |
| split-marked | 1.183 | 4.621 | 32.54 | 0.000 | 2.45 | 0.85 | 1932/1932 | — | 2 |
| split | 0.738 | 0.961 | 19.29 | 0.000 | 1.54 | 0.66 | — | — | — |

### display-preview

| Arm | Wall ms | CPU ms | P95 µs | Close ms | Peak MiB | Retained MiB | Blocks | Rows | Full inputs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| full | 0.784 | 3.462 | 19.50 | 0.000 | 2.25 | 0.78 | 0/218 | — | 71 |
| previous | 0.370 | 0.491 | 17.83 | 0.000 | 1.37 | 0.76 | 218/218 | — | 1 |
| incremental | 0.179 | 0.183 | 24.29 | 0.000 | 1.14 | 0.70 | 218/218 | — | 1 |
| vecto | 0.297 | 0.360 | 6.58 | 0.000 | 1.52 | 0.74 | 218/218 | — | 1 |
| vecto-main | 0.299 | 0.364 | 6.38 | 0.000 | 1.44 | 0.75 | 218/218 | — | 1 |
| hawk | 0.762 | 3.398 | 21.71 | 0.066 | 2.20 | 0.79 | 78/218 | — | 32 |
| qwen-cli | 0.995 | 3.714 | 28.13 | 0.000 | 1.49 | 0.97 | 218/218 | — | — |
| qwen-stock | 0.578 | 0.595 | 12.88 | 0.000 | 1.58 | 0.74 | 218/218 | — | 1 |
| split-marked | 1.128 | 3.819 | 25.87 | 0.000 | 2.16 | 0.79 | 218/218 | — | 0 |
| split | 0.830 | 3.532 | 18.33 | 0.000 | 1.78 | 0.67 | — | — | — |

[Raw time samples](timing.json) · [Memory samples](memory.json) · [Prefix audit](audit.json) · [Calculated metrics](summary.json)
