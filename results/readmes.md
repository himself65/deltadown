# Unmodified package READMEs

[Protocol](../bench/readmes.md) · [Raw pairs, mismatches and digests](readmes.json) · [Driver](../bench/readmes.mjs)

v26.15.1 · Apple M5 Max · Marked 18.1.2 · VectoJS 571430d. 2190 prefixes. Every candidate output, including links and past snapshots, matched stock Marked.

Wall and CPU are median milliseconds per stream. Write p95 is in microseconds. Each pair of numbers lists this library first and VectoJS second. Speedup is the median of 16 paired VectoJS times divided by ours. Values below 1× favor VectoJS. Only documents passing every parity check enter timing.

## Package READMEs

10 faster document medians out of 10 eligible. 0 excluded.

| Document | Exact writes by VectoJS | Recoveries / degraded writes | Wall ms | CPU ms | p95 µs | Speedup | Pairs won |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| marked 18.1.2 | 41/41 | 0 / 0 | 0.227 / 0.275 | 0.234 / 0.276 | 14.083 / 17.417 | 1.185× | 14/16 |
| react 19.3.1 | 14/14 | 0 / 0 | 0.021 / 0.055 | 0.021 / 0.056 | 4.959 / 8.667 | 2.772× | 16/16 |
| react-dom 19.3.1 | 13/13 | 0 / 0 | 0.018 / 0.029 | 0.018 / 0.029 | 4.000 / 5.375 | 1.660× | 16/16 |
| typescript 6.0.3 | 34/34 | 0 / 34 | 0.297 / 1.072 | 0.298 / 1.074 | 20.917 / 64.750 | 3.596× | 16/16 |
| vite 8.4.6 | 14/14 | 0 / 0 | 0.094 / 0.165 | 0.095 / 0.166 | 11.625 / 19.584 | 1.759× | 16/16 |
| vitest 5.1.2 | 4/4 | 0 / 0 | 0.009 / 0.013 | 0.009 / 0.013 | 4.000 / 4.541 | 1.438× | 15/16 |
| tsdown 0.23.13 | 22/22 | 8 / 8 | 0.341 / 0.497 | 0.344 / 0.498 | 27.583 / 49.625 | 1.460× | 16/16 |
| playwright 1.66.1 | 133/133 | 0 / 0 | 0.652 / 0.758 | 0.738 / 0.760 | 13.416 / 18.541 | 1.157× | 15/16 |
| postcss 8.5.35 | 14/14 | 3 / 4 | 0.080 / 0.121 | 0.081 / 0.121 | 11.333 / 22.167 | 1.534× | 16/16 |
| picomatch 4.0.7 | 343/343 | 0 / 0 | 2.013 / 7.638 | 2.075 / 8.736 | 15.833 / 92.459 | 3.789× | 16/16 |

## Biome language variants of one README

12 faster document medians out of 12 eligible. 0 excluded.

| Document | Exact writes by VectoJS | Recoveries / degraded writes | Wall ms | CPU ms | p95 µs | Speedup | Pairs won |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| README.md | 132/132 | 20 / 123 | 1.932 / 16.115 | 1.970 / 15.739 | 36.042 / 345.125 | 8.160× | 16/16 |
| README.es.md | 134/134 | 20 / 125 | 1.684 / 14.316 | 1.715 / 14.410 | 28.041 / 195.500 | 8.440× | 16/16 |
| README.fr.md | 136/136 | 20 / 127 | 1.598 / 13.606 | 1.618 / 13.686 | 26.000 / 170.958 | 8.426× | 16/16 |
| README.hi.md | 160/160 | 43 / 151 | 3.424 / 24.501 | 3.553 / 26.200 | 74.125 / 299.750 | 7.069× | 16/16 |
| README.ja.md | 116/116 | 23 / 107 | 1.651 / 10.855 | 1.663 / 10.920 | 34.625 / 170.875 | 6.564× | 16/16 |
| README.kr.md | 121/121 | 24 / 112 | 1.815 / 11.662 | 1.828 / 12.521 | 36.042 / 248.417 | 6.655× | 16/16 |
| README.pl.md | 134/134 | 21 / 125 | 1.783 / 14.075 | 1.784 / 14.131 | 30.042 / 200.583 | 7.809× | 16/16 |
| README.pt-BR.md | 127/127 | 23 / 118 | 1.599 / 11.943 | 1.600 / 12.017 | 26.666 / 159.166 | 7.598× | 16/16 |
| README.ru.md | 135/135 | 20 / 126 | 1.578 / 13.556 | 1.579 / 13.782 | 25.792 / 179.250 | 8.582× | 16/16 |
| README.uk.md | 134/134 | 24 / 125 | 1.716 / 12.948 | 1.717 / 13.005 | 25.916 / 163.334 | 7.489× | 16/16 |
| README.zh-CN.md | 113/113 | 23 / 104 | 1.960 / 10.635 | 1.925 / 10.613 | 39.000 / 204.375 | 6.074× | 16/16 |
| README.zh-TW.md | 116/116 | 24 / 107 | 1.915 / 11.489 | 1.990 / 11.283 | 43.167 / 195.792 | 5.992× | 16/16 |

## Work sent to the block lexer

P6 at `33aed7c` is a diagnostic control in the untimed audit. Both revisions matched all the reference prefixes. UTF-16 units count the total input to block calls, including repeated text. Local scans, inline calls, allocating arrays and rendering are outside these counters.

| Input | P6 units | P7 units | P6 calls | P7 calls |
| --- | ---: | ---: | ---: | ---: |
| marked | 4756 | 4756 | 27 | 27 |
| react | 0 | 0 | 0 | 0 |
| react-dom | 0 | 0 | 0 | 0 |
| typescript | 8145 | 8041 | 22 | 22 |
| vite | 1960 | 1657 | 10 | 10 |
| vitest | 81 | 81 | 2 | 2 |
| tsdown | 5544 | 5544 | 22 | 22 |
| playwright | 13455 | 12581 | 76 | 76 |
| postcss | 4212 | 2513 | 14 | 14 |
| picomatch | 35507 | 21039 | 149 | 149 |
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
