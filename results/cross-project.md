# Full-source results by output contract

Every update receives the complete source so far. A document qualifies only when every token graph including links, or every complete HTML string, matches stock Marked. Each speedup is the median of twelve paired control times divided by our time. Ratios below one favor the control. A dash excludes the entire document for that control.

Node v26.15.1 · Apple M5 Max · Marked 18.1.2 · 1267 synthetic prefixes. Natural GC is included. Full HTML includes counting UTF-8 bytes. These are separate timed pairs, so the ratios cannot rank the controls against one another.

[HaarNess](../bench/baselines/projection.md) · [Duya and Keryx](../bench/baselines/extra.md) · [Flowdown](../bench/baselines/flowdown.md) · [Other controls](../bench/baselines/field.md) · [Append benchmarks](README.md)

Native Flowdown and the local composition with Marked use different parsing and serialization rules. Their coverage is shown separately. The Duya adapter removes its CJK plugin for stock GFM. OpenTUI is its earlier Marked-based revision. HaarNess is measured with both an empty cache per stream and its usual shared cache across repetitions.

| Output | Control | Exact prefixes | Eligible documents | Wins | Minimum |
| --- | --- | ---: | ---: | ---: | ---: |
| Tokens | Duya, stock GFM | 1267/1267 | 15/15 | 15/15 | 1.678× |
| Tokens | Svelte windowing | 704/1267 | 7/15 | 7/7 | 7.979× |
| Tokens | OpenTUI snapshot | 0/1267 | 0/15 | — | — |
| HTML | HaarNess, shared cache | 1267/1267 | 15/15 | 15/15 | 1.987× |
| HTML | HaarNess, empty cache | 1267/1267 | 15/15 | 15/15 | 2.154× |
| HTML | Keryx | 1174/1267 | 13/15 | 13/13 | 1.421× |
| HTML | Lovia | 1267/1267 | 15/15 | 15/15 | 1.492× |
| HTML | Svelte windowing + Marked | 1267/1267 | 15/15 | 15/15 | 1.293× |
| HTML | Flowdown engine | 478/1267 | 1/15 | 1/1 | 3.975× |
| HTML | Flowdown blocks + Marked | 1267/1267 | 15/15 | 15/15 | 1.465× |

## Tokens

| Document | Duya, stock GFM | Svelte windowing | OpenTUI snapshot |
| --- | ---: | ---: | ---: |
| mixed-gfm | 3.604× | — | — |
| table-500 | 66.035× | 66.575× | — |
| table-random-200 | 50.862× | — | — |
| plain-long | 21.667× | 22.477× | — |
| rich-long | 35.377× | 44.929× | — |
| fence-long | 7.343× | — | — |
| late-defs | 2.400× | — | — |
| short-paragraphs | 4.805× | — | — |
| cue-review | 20.348× | 9.643× | — |
| last-bus | 3.907× | — | — |
| transfer-guide | 1.678× | — | — |
| departure-board | 53.175× | 44.182× | — |
| dispatch-log | 6.067× | — | — |
| display-preview | 5.292× | 7.979× | — |
| inspections | 19.746× | 19.164× | — |

## HTML

| Document | HaarNess, shared cache | HaarNess, empty cache | Keryx | Lovia | Svelte windowing + Marked | Flowdown engine | Flowdown blocks + Marked |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 1.987× | 2.265× | 1.789× | 2.334× | 2.928× | — | 1.938× |
| table-500 | 27.398× | 27.730× | 23.817× | 27.822× | 23.088× | — | 22.496× |
| table-random-200 | 24.745× | 24.074× | 20.311× | 24.132× | 20.890× | — | 22.560× |
| plain-long | 16.075× | 16.982× | 14.526× | 18.622× | 17.229× | — | 15.798× |
| rich-long | 22.064× | 27.547× | 22.325× | 25.310× | 24.982× | — | 25.491× |
| fence-long | 2.838× | 5.268× | 4.646× | 4.360× | 4.493× | 3.975× | 4.709× |
| late-defs | 2.163× | 2.326× | — | 2.017× | 1.854× | — | 1.465× |
| short-paragraphs | 2.111× | 2.154× | 1.421× | 1.492× | 1.617× | — | 1.752× |
| cue-review | 12.342× | 14.664× | 13.409× | 7.795× | 8.427× | — | 14.083× |
| last-bus | 3.398× | 3.787× | 2.382× | 3.225× | 2.397× | — | 2.735× |
| transfer-guide | 6.230× | 6.071× | — | 3.821× | 1.293× | — | 5.366× |
| departure-board | 27.173× | 25.544× | 20.849× | 22.627× | 20.451× | — | 23.889× |
| dispatch-log | 4.373× | 3.737× | 1.870× | 2.677× | 2.634× | — | 2.285× |
| display-preview | 3.749× | 4.963× | 2.836× | 3.161× | 5.685× | — | 2.387× |
| inspections | 16.307× | 18.733× | 13.972× | 17.835× | 13.476× | — | 13.973× |

Raw samples and mismatch counts are in [field.json](field.json), [extra.json](extra.json) [flowdown.json](flowdown.json) and [projection.json](projection.json). Rebuild with `npm run bench:snapshots`. Recheck existing samples with `npm run bench:cross` after building the library.
