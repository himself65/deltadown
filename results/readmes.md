# Unmodified package READMEs

[Protocol](../bench/readmes.md) · [Raw pairs, mismatches and digests](readmes.json) · [Driver](../bench/readmes.mjs)

v26.15.1 · Apple M5 Max · Marked 18.1.2 · VectoJS 571430d. 2190 prefixes. Every candidate output, including links and past snapshots, matched stock Marked.

Wall and CPU are median milliseconds per stream. Write p95 is in microseconds. Each pair of numbers lists this library first and VectoJS second. Speedup is the median of 16 paired VectoJS times divided by ours. Values below 1× favor VectoJS. Only documents passing every parity check enter timing.

## Package READMEs

10 faster document medians out of 10 eligible. 0 excluded.

| Document | Exact writes by VectoJS | Recoveries / degraded writes | Wall ms | CPU ms | p95 µs | Speedup | Pairs won |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| marked 18.1.2 | 41/41 | 0 / 0 | 0.220 / 0.276 | 0.222 / 0.277 | 12.333 / 18.209 | 1.242× | 15/16 |
| react 19.3.1 | 14/14 | 0 / 0 | 0.045 / 0.058 | 0.046 / 0.058 | 9.167 / 8.459 | 1.272× | 16/16 |
| react-dom 19.3.1 | 13/13 | 0 / 0 | 0.021 / 0.030 | 0.022 / 0.031 | 6.125 / 5.583 | 1.474× | 16/16 |
| typescript 6.0.3 | 34/34 | 0 / 34 | 0.294 / 1.113 | 0.295 / 1.114 | 21.667 / 67.250 | 3.778× | 16/16 |
| vite 8.4.6 | 14/14 | 0 / 0 | 0.099 / 0.165 | 0.100 / 0.167 | 16.166 / 19.791 | 1.680× | 16/16 |
| vitest 5.1.2 | 4/4 | 0 / 0 | 0.008 / 0.013 | 0.009 / 0.013 | 3.792 / 4.583 | 1.507× | 16/16 |
| tsdown 0.23.13 | 22/22 | 8 / 8 | 0.331 / 0.515 | 0.333 / 0.516 | 26.333 / 51.666 | 1.539× | 16/16 |
| playwright 1.66.1 | 133/133 | 0 / 0 | 0.660 / 0.759 | 0.720 / 0.760 | 14.458 / 17.625 | 1.136× | 15/16 |
| postcss 8.5.35 | 14/14 | 4 / 4 | 0.109 / 0.128 | 0.110 / 0.128 | 16.208 / 23.250 | 1.175× | 16/16 |
| picomatch 4.0.7 | 343/343 | 0 / 0 | 2.235 / 6.296 | 2.420 / 6.351 | 24.583 / 80.667 | 2.727× | 16/16 |

## Biome language variants of one README

12 faster document medians out of 12 eligible. 0 excluded.

| Document | Exact writes by VectoJS | Recoveries / degraded writes | Wall ms | CPU ms | p95 µs | Speedup | Pairs won |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| README.md | 132/132 | 20 / 123 | 1.434 / 12.151 | 1.468 / 13.296 | 24.291 / 150.458 | 8.373× | 16/16 |
| README.es.md | 134/134 | 20 / 125 | 1.425 / 12.688 | 1.426 / 13.892 | 24.458 / 175.416 | 8.757× | 16/16 |
| README.fr.md | 136/136 | 20 / 127 | 1.397 / 12.451 | 1.397 / 13.544 | 22.625 / 148.459 | 8.720× | 16/16 |
| README.hi.md | 160/160 | 43 / 151 | 3.296 / 23.103 | 3.571 / 25.044 | 74.125 / 271.916 | 7.112× | 16/16 |
| README.ja.md | 116/116 | 23 / 107 | 1.354 / 9.101 | 1.377 / 9.762 | 27.000 / 127.292 | 6.722× | 16/16 |
| README.kr.md | 121/121 | 24 / 112 | 1.593 / 10.455 | 1.594 / 11.544 | 27.875 / 139.917 | 6.488× | 16/16 |
| README.pl.md | 134/134 | 21 / 125 | 1.620 / 12.574 | 1.619 / 13.611 | 24.541 / 156.667 | 7.908× | 15/16 |
| README.pt-BR.md | 127/127 | 23 / 118 | 1.394 / 10.431 | 1.394 / 11.212 | 23.042 / 134.209 | 7.426× | 16/16 |
| README.ru.md | 135/135 | 20 / 126 | 1.519 / 12.885 | 1.555 / 15.152 | 25.625 / 164.916 | 8.337× | 16/16 |
| README.uk.md | 134/134 | 24 / 125 | 1.585 / 12.246 | 1.586 / 13.412 | 23.917 / 149.333 | 7.601× | 16/16 |
| README.zh-CN.md | 113/113 | 23 / 104 | 1.363 / 8.673 | 1.364 / 9.637 | 26.166 / 125.333 | 6.447× | 16/16 |
| README.zh-TW.md | 116/116 | 24 / 107 | 1.525 / 9.459 | 1.525 / 10.787 | 27.083 / 131.833 | 6.246× | 16/16 |

## Work sent to the block lexer

P4 at `e79c5ae` is a diagnostic control in the untimed audit. Both revisions matched all the reference prefixes. UTF-16 units count the total input to block calls, including repeated text. Local scans, inline calls, allocating arrays and rendering are outside these counters.

| Input | P4 units | P5 units | P4 calls | P5 calls |
| --- | ---: | ---: | ---: | ---: |
| marked | 7745 | 4889 | 33 | 27 |
| react | 2180 | 2180 | 7 | 7 |
| react-dom | 882 | 882 | 2 | 2 |
| typescript | 10077 | 8145 | 28 | 22 |
| vite | 1960 | 1960 | 10 | 10 |
| vitest | 380 | 81 | 4 | 2 |
| tsdown | 21631 | 5544 | 22 | 22 |
| playwright | 748037 | 15303 | 133 | 80 |
| postcss | 8698 | 4212 | 14 | 14 |
| picomatch | 316470 | 35957 | 199 | 150 |
| README.md | 666481 | 71676 | 132 | 129 |
| README.es.md | 687187 | 65842 | 134 | 131 |
| README.fr.md | 709799 | 70984 | 136 | 130 |
| README.hi.md | 998956 | 136623 | 160 | 160 |
| README.ja.md | 507745 | 67329 | 116 | 113 |
| README.kr.md | 554827 | 75200 | 121 | 119 |
| README.pl.md | 687928 | 72191 | 134 | 131 |
| README.pt-BR.md | 614334 | 76396 | 127 | 124 |
| README.ru.md | 698783 | 72246 | 135 | 130 |
| README.uk.md | 687932 | 76491 | 134 | 130 |
| README.zh-CN.md | 480466 | 74011 | 113 | 112 |
| README.zh-TW.md | 507669 | 75127 | 116 | 115 |

Translations share a template. They are reported separately from the ten package documents. The two recovery counters have different meanings. See the protocol for coverage and exclusions.
