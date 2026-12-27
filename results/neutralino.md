# Neutralino Python streaming HTML

[Upstream and method](../bench/baselines/neutralino.md) · [Raw samples](neutralino.json) · [Driver](../bench/neutralino.mjs)

v26.15.1 · Apple M5 Max · Marked 18.1.2 · 4 warmups · 12 alternating pairs per eligible document.

Both arms consume deltas and return complete HTML. The upstream port matched 1201/1267 prefixes. This library matched all prefixes and had a lower paired median on 13/13 eligible documents. Each pair shows marked-incremental first. The ratio is the median of control time divided by candidate time per round. Mismatches exclude the document. Write numbers start at one.

| Input | Updates | Raw fallbacks | Wall ms | CPU ms | Write p95 µs | Ratio | Pairs won | First mismatch |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 61 | 0 | 0.432 / 0.694 | 1.222 / 1.063 | 13.834 / 17.083 | 1.621× | 10/12 | — |
| table-500 | 72 | 0 | 2.681 / 60.882 | 2.881 / 63.678 | 60.458 / 1591.416 | 22.496× | 12/12 | — |
| table-random-200 | 83 | 0 | 1.407 / 30.308 | 1.446 / 31.234 | 26.666 / 672.000 | 21.687× | 12/12 | — |
| plain-long | 64 | 0 | 0.251 / 3.840 | 0.251 / 3.861 | 6.250 / 109.500 | 15.278× | 12/12 | — |
| rich-long | 64 | 0 | 0.299 / 7.101 | 0.305 / 7.236 | 6.875 / 208.250 | 23.756× | 12/12 | — |
| fence-long | 64 | 0 | 0.288 / 1.210 | 0.288 / 1.211 | 6.667 / 34.375 | 4.276× | 12/12 | — |
| late-defs | 73 | 3 | — | — | — | — | — | 72 |
| short-paragraphs | 52 | 0 | 0.231 / 0.305 | 0.236 / 0.323 | 6.917 / 6.792 | 1.337× | 12/12 | — |
| cue-review | 79 | 0 | 0.522 / 6.560 | 0.574 / 6.718 | 12.583 / 148.334 | 12.656× | 12/12 | — |
| last-bus | 107 | 8 | 0.193 / 0.517 | 0.706 / 1.306 | 6.291 / 10.834 | 2.682× | 12/12 | — |
| transfer-guide | 94 | 0 | — | — | — | — | — | 31 |
| departure-board | 103 | 103 | 2.027 / 39.293 | 2.024 / 40.120 | 30.458 / 714.708 | 19.392× | 12/12 | — |
| dispatch-log | 63 | 0 | 0.235 / 0.388 | 0.234 / 0.389 | 6.500 / 10.500 | 1.655× | 12/12 | — |
| display-preview | 71 | 0 | 0.257 / 0.586 | 0.258 / 0.594 | 5.583 / 17.125 | 2.271× | 12/12 | — |
| inspections | 217 | 41 | 1.806 / 14.303 | 1.805 / 14.476 | 16.125 / 122.709 | 7.908× | 12/12 | — |
