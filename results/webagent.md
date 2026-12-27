# WebAgent token snapshot comparison

Both implementations receive the entire source so far. The WebAgent adapter retains tokens for skipped blocks and flattens the groups returned by its internal lexer. Timing includes that conversion. This comparison excludes HTML and DOM work and does not measure the public WebAgent renderer.

Node v26.15.1 · Apple M5 Max · Marked 18.1.2 · 4 warmups · 12 measured pairs per eligible document.

[Method and pinned source](../bench/baselines/webagent.md) · [Driver](../bench/webagent.mjs) · [Samples](webagent.json)

Against stock Marked, marked-incremental matched 1267/1267 prefixes and the WebAgent adapter matched 1201/1267. Of the 15 documents, 13 qualified for timing. On 13 of those, marked-incremental had a median paired speedup above 1×.

## Prefix checks

Exact counts include the entire token graph and links. The next two columns check array elements and the links dictionary separately. Write numbers start at one. A single mismatch excludes the entire document from timing.

| Document | WebAgent exact | Elements | Links | First differing write |
| --- | ---: | ---: | ---: | ---: |
| mixed-gfm | 61/61 | 61/61 | 61/61 | — |
| table-500 | 72/72 | 72/72 | 72/72 | — |
| table-random-200 | 83/83 | 83/83 | 83/83 | — |
| plain-long | 64/64 | 64/64 | 64/64 | — |
| rich-long | 64/64 | 64/64 | 64/64 | — |
| fence-long | 64/64 | 64/64 | 64/64 | — |
| late-defs | 71/73 | 71/73 | 73/73 | 72 |
| short-paragraphs | 52/52 | 52/52 | 52/52 | — |
| cue-review | 79/79 | 79/79 | 79/79 | — |
| last-bus | 107/107 | 107/107 | 107/107 | — |
| transfer-guide | 30/94 | 30/94 | 31/94 | 31 |
| departure-board | 103/103 | 103/103 | 103/103 | — |
| dispatch-log | 63/63 | 63/63 | 63/63 | — |
| display-preview | 71/71 | 71/71 | 71/71 | — |
| inspections | 217/217 | 217/217 | 217/217 | — |

## Eligible documents

Times in milliseconds show the median wall and process CPU time per stream and the pooled p95 per update. Each time column lists marked-incremental first and the WebAgent adapter second. Speedup is the median of paired adapter wall time divided by marked-incremental wall time. Wins count pairs above 1×. Values below 1× favor the WebAgent adapter.

| Document | Wall | CPU | Update p95 | Speedup | Wins |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 0.233 / 0.755 | 0.300 / 1.833 | 0.008 / 0.018 | 3.613× | 12/12 |
| table-500 | 0.874 / 55.748 | 0.885 / 58.491 | 0.018 / 1.457 | 63.803× | 12/12 |
| table-random-200 | 0.568 / 27.648 | 0.581 / 28.453 | 0.010 / 0.624 | 48.591× | 12/12 |
| plain-long | 0.189 / 4.771 | 0.190 / 4.766 | 0.005 / 0.139 | 25.217× | 12/12 |
| rich-long | 0.156 / 7.059 | 0.157 / 7.076 | 0.004 / 0.206 | 45.327× | 12/12 |
| fence-long | 0.153 / 0.632 | 0.154 / 0.632 | 0.004 / 0.018 | 4.105× | 12/12 |
| short-paragraphs | 0.127 / 0.485 | 0.129 / 0.489 | 0.004 / 0.014 | 3.832× | 12/12 |
| cue-review | 0.351 / 6.657 | 0.370 / 6.688 | 0.010 / 0.148 | 19.078× | 12/12 |
| last-bus | 0.209 / 0.363 | 0.217 / 0.384 | 0.011 / 0.008 | 1.740× | 12/12 |
| departure-board | 0.712 / 34.921 | 0.756 / 36.247 | 0.012 / 0.631 | 48.381× | 12/12 |
| dispatch-log | 0.144 / 0.824 | 0.145 / 0.823 | 0.004 / 0.025 | 5.648× | 12/12 |
| display-preview | 0.183 / 1.070 | 0.184 / 1.691 | 0.004 / 0.025 | 5.982× | 12/12 |
| inspections | 0.733 / 14.917 | 0.781 / 15.034 | 0.008 / 0.131 | 20.702× | 12/12 |
