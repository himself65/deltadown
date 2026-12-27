# Neutralino Python streaming HTML

[Upstream and method](../bench/baselines/neutralino.md) · [Raw samples](neutralino.json) · [Driver](../bench/neutralino.mjs)

v26.15.1 · Apple M5 Max · Marked 18.1.2 · 4 warmups · 12 alternating pairs per eligible document.

Both arms consume deltas and return complete HTML. The upstream port matched 1201/1267 prefixes. This library matched all prefixes and had a lower paired median on 13/13 eligible documents. Each pair shows marked-incremental first. The ratio is the median of control time divided by candidate time per round. Mismatches exclude the document. Write numbers start at one.

| Input | Updates | Raw fallbacks | Wall ms | CPU ms | Write p95 µs | Ratio | Pairs won | First mismatch |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 0 | 0.516 / 0.673 | 0.720 / 1.353 | 14.709 / 17.458 | 1.483× | 12/12 | — |
| table-500 | 72 | 0 | 2.632 / 59.426 | 3.021 / 62.114 | 58.416 / 1537.792 | 22.689× | 12/12 | — |
| table-random-200 | 83 | 0 | 1.408 / 30.165 | 1.407 / 31.065 | 26.667 / 668.958 | 21.360× | 12/12 | — |
| plain-long | 64 | 0 | 0.263 / 4.035 | 0.270 / 4.157 | 8.042 / 117.791 | 15.894× | 12/12 | — |
| rich-long | 64 | 0 | 0.280 / 7.002 | 0.283 / 7.114 | 6.625 / 202.000 | 25.253× | 12/12 | — |
| fence-long | 64 | 0 | 0.281 / 1.201 | 0.281 / 1.202 | 6.541 / 33.833 | 4.243× | 12/12 | — |
| late-defs | 73 | 3 | — | — | — | — | — | 72 |
| short-paragraphs | 52 | 0 | 0.231 / 0.303 | 0.236 / 0.325 | 6.958 / 6.583 | 1.307× | 11/12 | — |
| cue-review | 79 | 0 | 0.528 / 6.467 | 0.548 / 6.591 | 12.375 / 143.083 | 12.160× | 12/12 | — |
| last-bus | 107 | 8 | 0.271 / 0.522 | 0.273 / 0.604 | 11.500 / 10.875 | 1.895× | 12/12 | — |
| transfer-guide | 94 | 0 | — | — | — | — | — | 31 |
| departure-board | 103 | 103 | 1.895 / 39.480 | 1.901 / 40.320 | 29.209 / 706.000 | 20.737× | 12/12 | — |
| dispatch-log | 63 | 0 | 0.235 / 0.384 | 0.235 / 0.951 | 6.459 / 10.458 | 1.629× | 12/12 | — |
| display-preview | 71 | 0 | 0.257 / 0.577 | 0.258 / 0.578 | 5.666 / 17.041 | 2.252× | 12/12 | — |
| inspections | 217 | 41 | 1.610 / 14.302 | 1.613 / 14.357 | 14.291 / 123.417 | 8.877× | 12/12 | — |
