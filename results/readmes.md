# Unmodified package READMEs

[Protocol](../bench/readmes.md) · [Raw pairs, mismatches and digests](readmes.json) · [Driver](../bench/readmes.mjs)

v26.15.1 · Apple M5 Max · Marked 18.1.2 · VectoJS 571430d. 2190 prefixes. Every candidate output, including links and past snapshots, matched stock Marked.

Wall and CPU are median milliseconds per stream. Write p95 is in microseconds. Each pair of numbers lists this library first and VectoJS second. Speedup is the median of 16 paired VectoJS times divided by ours. Values below 1× favor VectoJS. Only documents passing every parity check enter timing.

## Package READMEs

10 faster document medians out of 10 eligible. 0 excluded.

| Document | Exact writes by VectoJS | Recoveries / degraded writes | Wall ms | CPU ms | p95 µs | Speedup | Pairs won |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| marked 18.1.2 | 41/41 | 0 / 0 | 0.199 / 0.240 | 0.203 / 0.240 | 10.542 / 15.833 | 1.209× | 16/16 |
| react 19.3.1 | 14/14 | 0 / 0 | 0.020 / 0.054 | 0.021 / 0.054 | 4.583 / 8.000 | 2.796× | 16/16 |
| react-dom 19.3.1 | 13/13 | 0 / 0 | 0.016 / 0.028 | 0.017 / 0.028 | 3.625 / 5.125 | 1.703× | 16/16 |
| typescript 6.0.3 | 34/34 | 0 / 34 | 0.280 / 1.027 | 0.281 / 1.028 | 20.333 / 62.250 | 3.712× | 16/16 |
| vite 8.4.6 | 14/14 | 0 / 0 | 0.099 / 0.157 | 0.102 / 0.160 | 15.708 / 18.958 | 1.590× | 15/16 |
| vitest 5.1.2 | 4/4 | 0 / 0 | 0.009 / 0.013 | 0.009 / 0.014 | 3.834 / 4.708 | 1.478× | 16/16 |
| tsdown 0.23.13 | 22/22 | 8 / 8 | 0.389 / 0.512 | 0.419 / 0.572 | 32.958 / 54.708 | 1.439× | 15/16 |
| playwright 1.66.1 | 133/133 | 0 / 0 | 0.936 / 0.981 | 0.972 / 0.990 | 21.042 / 22.250 | 1.004× | 10/16 |
| postcss 8.5.35 | 14/14 | 4 / 4 | 0.114 / 0.139 | 0.115 / 0.140 | 19.375 / 25.458 | 1.154× | 14/16 |
| picomatch 4.0.7 | 343/343 | 0 / 0 | 2.319 / 6.443 | 2.320 / 7.223 | 25.125 / 81.708 | 2.800× | 16/16 |

## Biome language variants of one README

12 faster document medians out of 12 eligible. 0 excluded.

| Document | Exact writes by VectoJS | Recoveries / degraded writes | Wall ms | CPU ms | p95 µs | Speedup | Pairs won |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| README.md | 132/132 | 20 / 123 | 1.476 / 12.172 | 1.489 / 12.315 | 23.834 / 154.500 | 8.213× | 16/16 |
| README.es.md | 134/134 | 20 / 125 | 1.448 / 12.374 | 1.466 / 12.482 | 23.542 / 155.000 | 8.703× | 16/16 |
| README.fr.md | 136/136 | 20 / 127 | 1.418 / 12.515 | 1.418 / 12.556 | 22.875 / 155.125 | 8.854× | 16/16 |
| README.hi.md | 160/160 | 43 / 151 | 3.258 / 23.470 | 3.268 / 23.607 | 71.166 / 275.458 | 7.277× | 16/16 |
| README.ja.md | 116/116 | 23 / 107 | 1.448 / 9.651 | 1.449 / 9.776 | 27.792 / 140.875 | 6.709× | 16/16 |
| README.kr.md | 121/121 | 24 / 112 | 1.614 / 10.524 | 1.615 / 10.620 | 28.625 / 145.500 | 6.580× | 16/16 |
| README.pl.md | 134/134 | 21 / 125 | 1.579 / 12.612 | 1.579 / 12.613 | 23.875 / 159.541 | 7.977× | 16/16 |
| README.pt-BR.md | 127/127 | 23 / 118 | 1.463 / 11.189 | 1.464 / 11.367 | 24.500 / 148.125 | 7.617× | 16/16 |
| README.ru.md | 135/135 | 20 / 126 | 1.426 / 12.605 | 1.435 / 12.727 | 23.208 / 156.792 | 8.846× | 16/16 |
| README.uk.md | 134/134 | 24 / 125 | 1.591 / 12.257 | 1.583 / 12.346 | 24.166 / 155.083 | 7.656× | 16/16 |
| README.zh-CN.md | 113/113 | 23 / 104 | 1.351 / 8.484 | 1.352 / 8.579 | 26.000 / 124.500 | 6.313× | 16/16 |
| README.zh-TW.md | 116/116 | 24 / 107 | 1.459 / 9.347 | 1.460 / 9.443 | 26.250 / 134.750 | 6.356× | 16/16 |

## Work sent to the block lexer

P5 at `58f0f29` is a diagnostic control in the untimed audit. Both revisions matched all the reference prefixes. UTF-16 units count the total input to block calls, including repeated text. Local scans, inline calls, allocating arrays and rendering are outside these counters.

| Input | P5 units | P6 units | P5 calls | P6 calls |
| --- | ---: | ---: | ---: | ---: |
| marked | 4889 | 4756 | 27 | 27 |
| react | 2180 | 0 | 7 | 0 |
| react-dom | 882 | 0 | 2 | 0 |
| typescript | 8145 | 8145 | 22 | 22 |
| vite | 1960 | 1960 | 10 | 10 |
| vitest | 81 | 81 | 2 | 2 |
| tsdown | 5544 | 5544 | 22 | 22 |
| playwright | 15303 | 13455 | 80 | 76 |
| postcss | 4212 | 4212 | 14 | 14 |
| picomatch | 35957 | 35507 | 150 | 149 |
| README.md | 71676 | 71676 | 129 | 129 |
| README.es.md | 65842 | 65842 | 131 | 131 |
| README.fr.md | 70984 | 70984 | 130 | 130 |
| README.hi.md | 136623 | 136623 | 160 | 160 |
| README.ja.md | 67329 | 67329 | 113 | 113 |
| README.kr.md | 75200 | 75200 | 119 | 119 |
| README.pl.md | 72191 | 72191 | 131 | 131 |
| README.pt-BR.md | 76396 | 76396 | 124 | 124 |
| README.ru.md | 72246 | 72246 | 130 | 130 |
| README.uk.md | 76491 | 76491 | 130 | 130 |
| README.zh-CN.md | 74011 | 74011 | 112 | 112 |
| README.zh-TW.md | 75127 | 75127 | 115 | 115 |

Translations share a template. They are reported separately from the ten package documents. The two recovery counters have different meanings. See the protocol for coverage and exclusions.
