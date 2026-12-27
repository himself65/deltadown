# Mixed Markdown write latency

[Source chunks](../fixtures/cases.ts) · [Raw timings](timing.json) · [Analysis](../bench/latency.mjs)

Each arm has its own pooled p95 across all 20 measured streams. The tables show the eight positions with the most writes at or above that threshold. Ties favor earlier positions. Medians include every round at the given position. Offsets count UTF-16 units after each update. Token types show the last block before and after the update. The candidate block counters come from one separate untimed replay. Concentration at a position does not identify how much time belongs to each operation.

## marked-incremental

Pooled p95 was 24.08 µs. Of 1220 writes, 62 reached that threshold.

| Write | Offset | Last block | Median µs | At or above p95 | Block calls | Units |
| ---: | ---: | --- | ---: | ---: | ---: | ---: |
| 10 | 801 | paragraph → paragraph | 42.90 | 19 | 1 | 3 |
| 11 | 882 | paragraph → paragraph | 41.81 | 18 | 1 | 84 |
| 26 | 2085 | table → paragraph | 25.56 | 13 | 1 | 116 |
| 41 | 3288 | table → paragraph | 14.96 | 4 | 1 | 117 |
| 1 | 80 | start → paragraph | 13.37 | 3 | 0 | 0 |
| 4 | 320 | list → paragraph | 7.81 | 1 | 0 | 0 |
| 7 | 561 | paragraph → code | 3.15 | 1 | 0 | 0 |
| 8 | 641 | code → paragraph | 5.54 | 1 | 0 | 0 |

## VectoJS main

Pooled p95 was 22.83 µs. Of 1220 writes, 63 reached that threshold.

| Write | Offset | Last block | Median µs | At or above p95 |
| ---: | ---: | --- | ---: | ---: |
| 5 | 400 | paragraph → heading | 27.96 | 18 |
| 1 | 80 | start → paragraph | 20.73 | 9 |
| 50 | 4009 | paragraph → paragraph | 20.27 | 6 |
| 3 | 240 | paragraph → list | 18.02 | 5 |
| 20 | 1603 | paragraph → paragraph | 21.29 | 5 |
| 4 | 320 | list → paragraph | 18.21 | 4 |
| 35 | 2806 | paragraph → paragraph | 21.04 | 3 |
| 40 | 3207 | paragraph → table | 12.10 | 2 |
