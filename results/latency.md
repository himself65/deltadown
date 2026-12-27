# Mixed Markdown write latency

[Source chunks](../fixtures/cases.ts) · [Raw timings](timing.json) · [Analysis](../bench/latency.mjs)

Each arm has its own pooled p95 across all 20 measured streams. The tables show the eight positions with the most writes at or above that threshold. Ties favor earlier positions. Medians include every round at the given position. Offsets count UTF-16 units after each update. Token types show the last block before and after the update. The candidate block counters come from one separate untimed replay. Concentration at a position does not identify how much time belongs to each operation.

## marked-incremental

Pooled p95 was 18.12 µs. Of 1220 writes, 62 reached that threshold.

| Write | Offset | Last block | Median µs | At or above p95 | Block calls | Units |
| ---: | ---: | --- | ---: | ---: | ---: | ---: |
| 10 | 801 | paragraph → paragraph | 33.65 | 19 | 1 | 3 |
| 11 | 882 | paragraph → paragraph | 35.37 | 19 | 1 | 84 |
| 26 | 2085 | table → paragraph | 23.27 | 18 | 1 | 116 |
| 41 | 3288 | table → paragraph | 14.04 | 4 | 1 | 117 |
| 8 | 641 | code → paragraph | 4.94 | 1 | 0 | 0 |
| 40 | 3207 | paragraph → table | 6.52 | 1 | 1 | 53 |
| 1 | 80 | start → paragraph | 9.10 | 0 | 0 | 0 |
| 2 | 160 | paragraph → paragraph | 6.77 | 0 | 0 | 0 |

## VectoJS main

Pooled p95 was 20.92 µs. Of 1220 writes, 62 reached that threshold.

| Write | Offset | Last block | Median µs | At or above p95 |
| ---: | ---: | --- | ---: | ---: |
| 5 | 400 | paragraph → heading | 25.44 | 18 |
| 20 | 1603 | paragraph → paragraph | 20.96 | 11 |
| 35 | 2806 | paragraph → paragraph | 20.15 | 8 |
| 1 | 80 | start → paragraph | 17.46 | 4 |
| 24 | 1924 | paragraph → paragraph | 13.79 | 3 |
| 47 | 3769 | paragraph → list | 10.29 | 3 |
| 50 | 4009 | paragraph → paragraph | 19.40 | 3 |
| 42 | 3368 | paragraph → paragraph | 11.75 | 2 |
