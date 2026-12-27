# Full-source results by output contract

Every update receives the complete source so far. A document qualifies only when every token graph including links, or every complete HTML string, matches stock Marked. Each speedup is the median of twelve paired control times divided by our time. Ratios below one favor the control. A dash excludes the entire document for that control.

Node v26.15.1 · Apple M5 Max · Marked 18.1.2 · 1267 synthetic prefixes. Natural GC is included. Full HTML includes counting UTF-8 bytes. These are separate timed pairs, so the ratios cannot rank the controls against one another.

[HaarNess](../bench/baselines/projection.md) · [Duya and Keryx](../bench/baselines/extra.md) · [Flowdown](../bench/baselines/flowdown.md) · [Other controls](../bench/baselines/field.md) · [Append benchmarks](README.md)

Native Flowdown and the local composition with Marked use different parsing and serialization rules. Their coverage is shown separately. The Duya adapter removes its CJK plugin for stock GFM. OpenTUI is its earlier Marked-based revision. HaarNess is measured with both an empty cache per stream and its usual shared cache across repetitions.

| Output | Control | Exact prefixes | Eligible documents | Wins | Minimum |
| --- | --- | ---: | ---: | ---: | ---: |
| Tokens | Duya, stock GFM | 1267/1267 | 15/15 | 15/15 | 1.675× |
| Tokens | Svelte windowing | 704/1267 | 7/15 | 7/7 | 7.935× |
| Tokens | OpenTUI snapshot | 0/1267 | 0/15 | — | — |
| HTML | HaarNess, shared cache | 1267/1267 | 15/15 | 15/15 | 2.101× |
| HTML | HaarNess, empty cache | 1267/1267 | 15/15 | 15/15 | 2.162× |
| HTML | Keryx | 1174/1267 | 13/15 | 13/13 | 1.520× |
| HTML | Lovia | 1267/1267 | 15/15 | 15/15 | 2.088× |
| HTML | Svelte windowing + Marked | 1267/1267 | 15/15 | 15/15 | 1.256× |
| HTML | Flowdown engine | 478/1267 | 1/15 | 1/1 | 3.832× |
| HTML | Flowdown blocks + Marked | 1267/1267 | 15/15 | 15/15 | 1.472× |

## Tokens

| Document | Duya, stock GFM | Svelte windowing | OpenTUI snapshot |
| --- | ---: | ---: | ---: |
| mixed-gfm | 3.165× | — | — |
| table-500 | 57.465× | 66.098× | — |
| table-random-200 | 45.967× | — | — |
| plain-long | 25.237× | 23.909× | — |
| rich-long | 46.100× | 45.161× | — |
| fence-long | 7.670× | — | — |
| late-defs | 2.297× | — | — |
| short-paragraphs | 5.060× | — | — |
| cue-review | 18.549× | 19.459× | — |
| last-bus | 2.693× | — | — |
| transfer-guide | 1.675× | — | — |
| departure-board | 50.062× | 54.767× | — |
| dispatch-log | 6.343× | — | — |
| display-preview | 6.168× | 7.935× | — |
| inspections | 20.530× | 20.885× | — |

## HTML

| Document | HaarNess, shared cache | HaarNess, empty cache | Keryx | Lovia | Svelte windowing + Marked | Flowdown engine | Flowdown blocks + Marked |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 2.101× | 2.257× | 1.928× | 2.502× | 2.999× | — | 2.082× |
| table-500 | 26.082× | 28.871× | 22.234× | 25.545× | 23.290× | — | 23.034× |
| table-random-200 | 24.795× | 22.728× | 21.620× | 22.864× | 20.133× | — | 22.323× |
| plain-long | 15.719× | 16.516× | 17.489× | 19.879× | 17.595× | — | 16.233× |
| rich-long | 21.274× | 26.064× | 25.500× | 25.165× | 24.748× | — | 23.384× |
| fence-long | 2.852× | 5.350× | 4.679× | 5.759× | 4.854× | 3.832× | 4.688× |
| late-defs | 2.111× | 2.275× | — | 2.088× | 1.635× | — | 1.472× |
| short-paragraphs | 2.189× | 2.162× | 1.520× | 2.497× | 2.633× | — | 1.808× |
| cue-review | 12.018× | 13.629× | 11.978× | 15.074× | 14.238× | — | 13.159× |
| last-bus | 2.107× | 2.626× | 1.790× | 2.890× | 1.881× | — | 2.028× |
| transfer-guide | 6.232× | 6.054× | — | 5.064× | 1.256× | — | 5.370× |
| departure-board | 22.072× | 24.630× | 17.905× | 21.010× | 15.572× | — | 18.334× |
| dispatch-log | 2.847× | 2.647× | 2.028× | 2.931× | 2.693× | — | 2.046× |
| display-preview | 3.316× | 3.947× | 2.891× | 3.585× | 5.707× | — | 2.732× |
| inspections | 14.057× | 18.195× | 13.603× | 22.415× | 18.390× | — | 14.745× |

Raw samples and mismatch counts are in [field.json](field.json), [extra.json](extra.json) [flowdown.json](flowdown.json) and [projection.json](projection.json). Rebuild with `npm run bench:snapshots`. Recheck existing samples with `npm run bench:cross` after building the library.
