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
| mixed-gfm | 0.261 / 0.857 | 0.349 / 1.925 | 0.010 / 0.027 | 3.327× | 12/12 |
| table-500 | 0.912 / 58.682 | 0.988 / 61.218 | 0.020 / 1.529 | 65.870× | 12/12 |
| table-random-200 | 0.604 / 29.075 | 0.615 / 30.213 | 0.011 / 0.681 | 49.811× | 12/12 |
| plain-long | 0.219 / 4.775 | 0.217 / 4.737 | 0.005 / 0.139 | 22.122× | 12/12 |
| rich-long | 0.169 / 7.590 | 0.171 / 7.724 | 0.004 / 0.220 | 43.366× | 12/12 |
| fence-long | 0.170 / 0.671 | 0.171 / 0.665 | 0.005 / 0.019 | 3.868× | 12/12 |
| short-paragraphs | 0.150 / 0.575 | 0.150 / 0.625 | 0.004 / 0.016 | 4.032× | 12/12 |
| cue-review | 0.403 / 7.380 | 0.447 / 7.501 | 0.012 / 0.164 | 17.973× | 12/12 |
| last-bus | 0.144 / 0.397 | 0.146 / 0.599 | 0.006 / 0.009 | 2.757× | 12/12 |
| departure-board | 0.793 / 39.253 | 0.814 / 40.746 | 0.013 / 0.718 | 49.168× | 12/12 |
| dispatch-log | 0.205 / 1.036 | 0.205 / 1.037 | 0.006 / 0.030 | 5.083× | 12/12 |
| display-preview | 0.248 / 1.208 | 0.248 / 1.234 | 0.005 / 0.028 | 5.293× | 12/12 |
| inspections | 0.818 / 16.093 | 0.861 / 16.254 | 0.010 / 0.152 | 19.808× | 12/12 |
