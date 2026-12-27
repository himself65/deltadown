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
| mixed-gfm | 0.198 / 0.711 | 0.226 / 1.841 | 0.007 / 0.016 | 3.615× | 12/12 |
| table-500 | 0.915 / 58.116 | 0.966 / 60.876 | 0.020 / 1.569 | 62.398× | 12/12 |
| table-random-200 | 0.514 / 25.309 | 0.575 / 25.959 | 0.010 / 0.583 | 48.723× | 12/12 |
| plain-long | 0.181 / 4.355 | 0.181 / 4.353 | 0.006 / 0.126 | 23.988× | 12/12 |
| rich-long | 0.156 / 6.733 | 0.157 / 6.736 | 0.003 / 0.195 | 43.171× | 12/12 |
| fence-long | 0.145 / 0.603 | 0.146 / 0.603 | 0.004 / 0.017 | 4.165× | 12/12 |
| short-paragraphs | 0.120 / 0.459 | 0.122 / 0.468 | 0.003 / 0.013 | 3.864× | 12/12 |
| cue-review | 0.355 / 6.469 | 0.373 / 6.664 | 0.011 / 0.145 | 18.154× | 12/12 |
| last-bus | 0.218 / 0.357 | 0.222 / 0.360 | 0.011 / 0.008 | 1.630× | 12/12 |
| departure-board | 0.655 / 33.143 | 0.655 / 33.987 | 0.011 / 0.598 | 51.033× | 12/12 |
| dispatch-log | 0.140 / 0.913 | 0.140 / 0.914 | 0.004 / 0.026 | 6.585× | 12/12 |
| display-preview | 0.175 / 1.100 | 0.184 / 1.250 | 0.004 / 0.025 | 6.305× | 12/12 |
| inspections | 1.121 / 14.519 | 1.122 / 14.588 | 0.012 / 0.127 | 12.828× | 12/12 |
