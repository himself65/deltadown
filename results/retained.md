# Retained heap and block lexer work

[Method](../bench/retained.md) · [Raw samples and digests](retained.json) · [Driver](../bench/retained.mjs)

v26.15.1 · V8 14.6.202.34-node.59 · Apple M5 Max · Marked 18.1.2. Each stream receives 65,536 ASCII bytes in 2731 updates. The three engines agreed on every output length and on the complete final output.

Each triple shows **before the fix (d8692f4) / current / stock Marked**. Retained heap is the change in live JS heap after forced GC, in MiB. Work counts UTF-16 units supplied to the block lexer, divided by document length. Times are single cold stream totals in milliseconds. Small differences can reflect startup and host load.

| Input | API | Retained MiB | Block input × | Wall ms | CPU ms |
| --- | --- | ---: | ---: | ---: | ---: |
| list | write | 46.05 / 2.11 / 1.83 | 1.5162 / 1.5162 / 1366.1666 | 41.62 / 34.51 / 2575.27 | 55.61 / 44.88 / 2640.99 |
| tasks | write | 38.30 / 1.84 / 2.05 | 0.4934 / 0.4934 / 1366.1666 | 198.58 / 183.07 / 9319.53 | 211.66 / 193.06 / 9371.69 |
| loose tasks | write | 39.25 / 2.01 / 2.19 | 0.8486 / 0.8486 / 1366.1666 | 172.39 / 159.73 / 8849.34 | 186.38 / 172.08 / 8941.30 |
| links | write | 27.98 / 1.62 / 1.47 | 0.0011 / 0.0011 / 1366.1666 | 189.54 / 176.69 / 1528.76 | 202.41 / 186.09 / 1566.18 |
| table | parse | 87.44 / 2.21 / 0.86 | 0.0004 / 0.0004 / 1366.1666 | 100.48 / 89.77 / 2055.64 | 119.35 / 101.31 / 2106.93 |
| fence | parse | 86.10 / 0.87 / 0.41 | 0.0000 / 0.0000 / 1366.1666 | 60.54 / 47.23 / 190.98 | 74.33 / 54.93 / 197.76 |
| TS then prose | write | 1.81 / 1.61 / 1.86 | 1366.1663 / 0.0007 / 1366.1666 | 1142.08 / 17.59 / 2395.25 | 1180.33 / 24.09 / 2457.02 |
| Python then prose | write | 1.16 / 1.16 / 1.86 | 0.0004 / 0.0004 / 1366.1666 | 7.16 / 6.97 / 2413.32 | 13.49 / 13.10 / 2473.13 |

## Work by incremental build

Pairs show **before the fix / current**. Stock Marked receives 89533096 units in 2731 full block calls for each stream. The recovery counter covers reference recovery only.

| Input | Block units | Block calls | Full calls | Recoveries |
| --- | ---: | ---: | ---: | ---: |
| list | 99365 / 99365 | 1709 / 1709 | 2 / 2 | 0 / 0 |
| tasks | 32333 / 32333 | 499 / 499 | 0 / 0 | 0 / 0 |
| loose tasks | 55615 / 55615 | 811 / 811 | 0 / 0 | 0 / 0 |
| links | 72 / 72 | 2 / 2 | 2 / 2 | 0 / 0 |
| table | 24 / 24 | 1 / 1 | 1 / 1 | 0 / 0 |
| fence | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 |
| TS then prose | 89533072 / 48 | 2730 / 1 | 2730 / 1 | 2730 / 1 |
| Python then prose | 24 / 24 | 1 / 1 | 1 / 1 | 1 / 1 |

The length check covers top-level token counts or HTML byte counts. Full token and HTML comparisons run at the final prefix. Block counters exclude inline work, scanning and rendering. The two parse cases also time HTML creation and consumption.
