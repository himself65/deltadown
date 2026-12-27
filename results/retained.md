# Retained heap and block lexer work

[Method](../bench/retained.md) · [Raw samples and digests](retained.json) · [Driver](../bench/retained.mjs)

v26.15.1 · V8 14.6.202.34-node.59 · Apple M5 Max · Marked 18.1.2. Each stream receives 65,536 ASCII bytes in 2731 updates. The three engines agreed on every output length and on the complete final output.

Each triple shows **before the fix (d8692f4) / current / stock Marked**. Retained heap is the change in live JS heap after forced GC, in MiB. Work counts UTF-16 units supplied to the block lexer, divided by document length. Times are single cold stream totals in milliseconds. Small differences can reflect startup and host load.

| Input | API | Retained MiB | Block input × | Wall ms | CPU ms |
| --- | --- | ---: | ---: | ---: | ---: |
| list | write | 46.05 / 2.13 / 1.83 | 1.5162 / 1.5162 / 1366.1666 | 42.84 / 38.94 / 2420.77 | 57.06 / 49.99 / 2480.72 |
| tasks | write | 38.30 / 1.84 / 2.05 | 0.4934 / 0.4934 / 1366.1666 | 186.54 / 172.16 / 9821.50 | 200.29 / 183.26 / 9769.78 |
| loose tasks | write | 39.25 / 2.01 / 2.19 | 0.8486 / 0.8486 / 1366.1666 | 179.79 / 162.26 / 9050.37 | 195.51 / 174.91 / 9140.21 |
| links | write | 27.98 / 1.62 / 1.47 | 0.0011 / 0.0011 / 1366.1666 | 196.84 / 178.43 / 1587.94 | 206.39 / 184.68 / 1604.76 |
| table | parse | 87.44 / 2.22 / 0.86 | 0.0004 / 0.0004 / 1366.1666 | 107.72 / 91.20 / 2311.92 | 125.83 / 103.60 / 2283.66 |
| fence | parse | 86.10 / 0.87 / 0.41 | 0.0000 / 0.0000 / 1366.1666 | 74.45 / 49.50 / 199.45 | 85.05 / 58.49 / 206.18 |
| TS then prose | write | 1.81 / 1.31 / 1.86 | 1366.1663 / 0.0000 / 1366.1666 | 1175.03 / 9.58 / 2383.85 | 1217.11 / 16.34 / 2448.05 |
| Python then prose | write | 1.15 / 1.18 / 1.86 | 0.0004 / 0.0000 / 1366.1666 | 7.34 / 6.77 / 2430.33 | 13.57 / 13.34 / 2492.86 |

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
| TS then prose | 89533072 / 0 | 2730 / 0 | 2730 / 0 | 2730 / 0 |
| Python then prose | 24 / 0 | 1 / 0 | 1 / 0 | 1 / 0 |

The length check covers top-level token counts or HTML byte counts. Full token and HTML comparisons run at the final prefix. Block counters exclude inline work, scanning and rendering. The two parse cases also time HTML creation and consumption.
