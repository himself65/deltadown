# Full-source results by output contract

Every update receives the complete source so far. A document qualifies only when every token graph including links, or every complete HTML string, matches stock Marked. Each speedup is the median of twelve paired control times divided by our time. Ratios below one favor the control. A dash excludes the entire document for that control.

Node v26.15.1 · Apple M5 Max · Marked 18.1.2 · 1267 synthetic prefixes. Natural GC is included. Full HTML includes counting UTF-8 bytes. These are separate timed pairs, so the ratios cannot rank the controls against one another.

[HaarNess](../bench/baselines/projection.md) · [Duya and Keryx](../bench/baselines/extra.md) · [Flowdown](../bench/baselines/flowdown.md) · [Other controls](../bench/baselines/field.md) · [Append benchmarks](README.md)

Native Flowdown and the local composition with Marked use different parsing and serialization rules. Their coverage is shown separately. The Duya adapter removes its CJK plugin for stock GFM. OpenTUI is its earlier Marked-based revision. HaarNess is measured with both an empty cache per stream and its usual shared cache across repetitions.

| Output | Control | Exact prefixes | Eligible documents | Wins | Minimum |
| --- | --- | ---: | ---: | ---: | ---: |
| Tokens | Duya, stock GFM | 1267/1267 | 15/15 | 15/15 | 1.246× |
| Tokens | Svelte windowing | 704/1267 | 7/15 | 7/7 | 8.893× |
| Tokens | OpenTUI snapshot | 0/1267 | 0/15 | — | — |
| HTML | HaarNess, shared cache | 1267/1267 | 15/15 | 15/15 | 2.019× |
| HTML | HaarNess, empty cache | 1267/1267 | 15/15 | 15/15 | 2.100× |
| HTML | Keryx | 1174/1267 | 13/15 | 13/13 | 1.114× |
| HTML | Lovia | 1267/1267 | 15/15 | 15/15 | 1.339× |
| HTML | Svelte windowing + Marked | 1267/1267 | 15/15 | 15/15 | 1.162× |
| HTML | Flowdown engine | 478/1267 | 1/15 | 1/1 | 3.770× |
| HTML | Flowdown blocks + Marked | 1267/1267 | 15/15 | 15/15 | 1.464× |

## Tokens

| Document | Duya, stock GFM | Svelte windowing | OpenTUI snapshot |
| --- | ---: | ---: | ---: |
| mixed-gfm | 4.170× | — | — |
| table-500 | 67.180× | 70.100× | — |
| table-random-200 | 60.192× | — | — |
| plain-long | 26.765× | 24.009× | — |
| rich-long | 48.315× | 45.904× | — |
| fence-long | 7.720× | — | — |
| late-defs | 2.366× | — | — |
| short-paragraphs | 5.115× | — | — |
| cue-review | 20.459× | 10.684× | — |
| last-bus | 2.851× | — | — |
| transfer-guide | 1.721× | — | — |
| departure-board | 51.401× | 47.849× | — |
| dispatch-log | 6.187× | — | — |
| display-preview | 1.246× | 8.893× | — |
| inspections | 11.347× | 20.612× | — |

## HTML

| Document | HaarNess, shared cache | HaarNess, empty cache | Keryx | Lovia | Svelte windowing + Marked | Flowdown engine | Flowdown blocks + Marked |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 2.086× | 2.263× | 1.790× | 2.329× | 3.174× | — | 1.990× |
| table-500 | 26.371× | 26.722× | 22.769× | 27.627× | 21.176× | — | 22.828× |
| table-random-200 | 23.514× | 24.199× | 21.430× | 24.606× | 20.231× | — | 21.299× |
| plain-long | 17.697× | 18.135× | 16.530× | 19.989× | 16.769× | — | 14.853× |
| rich-long | 22.054× | 26.556× | 24.504× | 25.641× | 24.197× | — | 24.561× |
| fence-long | 2.804× | 5.190× | 4.736× | 5.738× | 4.818× | 3.770× | 4.601× |
| late-defs | 2.019× | 2.216× | — | 2.134× | 1.630× | — | 1.464× |
| short-paragraphs | 2.091× | 2.100× | 1.580× | 1.339× | 1.337× | — | 1.787× |
| cue-review | 11.934× | 14.098× | 13.647× | 9.356× | 9.457× | — | 13.393× |
| last-bus | 2.266× | 2.763× | 2.114× | 3.027× | 1.823× | — | 2.011× |
| transfer-guide | 6.001× | 6.461× | — | 4.842× | 1.162× | — | 5.592× |
| departure-board | 25.310× | 26.024× | 20.285× | 14.324× | 20.148× | — | 22.193× |
| dispatch-log | 3.471× | 3.581× | 1.878× | 2.876× | 2.634× | — | 1.982× |
| display-preview | 4.285× | 5.263× | 1.114× | 3.490× | 6.840× | — | 2.562× |
| inspections | 16.942× | 18.347× | 9.353× | 15.714× | 15.548× | — | 14.988× |

Raw samples and mismatch counts are in [field.json](field.json), [extra.json](extra.json) [flowdown.json](flowdown.json) and [projection.json](projection.json). Rebuild with `npm run bench:snapshots`. Recheck existing samples with `npm run bench:cross` after building the library.
