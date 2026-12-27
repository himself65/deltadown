# Full-source results by output contract

Every update receives the complete source so far. A document qualifies only when every token graph including links, or every complete HTML string, matches stock Marked. Each speedup is the median of twelve paired control times divided by our time. Ratios below one favor the control. A dash excludes the entire document for that control.

Node v26.15.1 · Apple M5 Max · Marked 18.1.2 · 1267 synthetic prefixes. Natural GC is included. Full HTML includes counting UTF-8 bytes. These are separate timed pairs, so the ratios cannot rank the controls against one another.

[Duya and Keryx](../bench/baselines/extra.md) · [Flowdown](../bench/baselines/flowdown.md) · [Other controls](../bench/baselines/field.md) · [Append benchmarks](README.md)

Native Flowdown and the local composition with Marked use different parsing and serialization rules. Their coverage is shown separately. The Duya adapter removes its CJK plugin for stock GFM. OpenTUI is its earlier Marked-based revision.

| Output | Control | Exact prefixes | Eligible documents | Wins | Minimum |
| --- | --- | ---: | ---: | ---: | ---: |
| Tokens | Duya, stock GFM | 1267/1267 | 15/15 | 15/15 | 1.269× |
| Tokens | Svelte windowing | 704/1267 | 7/15 | 7/7 | 7.722× |
| Tokens | OpenTUI snapshot | 0/1267 | 0/15 | — | — |
| HTML | Keryx | 1174/1267 | 13/15 | 13/13 | 1.247× |
| HTML | Lovia | 1267/1267 | 15/15 | 15/15 | 2.106× |
| HTML | Svelte windowing + Marked | 1267/1267 | 15/15 | 15/15 | 1.256× |
| HTML | Flowdown engine | 478/1267 | 1/15 | 1/1 | 3.639× |
| HTML | Flowdown blocks + Marked | 1267/1267 | 15/15 | 15/15 | 1.040× |

## Tokens

| Document | Duya, stock GFM | Svelte windowing | OpenTUI snapshot |
| --- | ---: | ---: | ---: |
| mixed-gfm | 3.466× | — | — |
| table-500 | 63.547× | 63.882× | — |
| table-random-200 | 49.582× | — | — |
| plain-long | 21.262× | 23.386× | — |
| rich-long | 42.087× | 44.832× | — |
| fence-long | 4.833× | — | — |
| late-defs | 2.230× | — | — |
| short-paragraphs | 3.735× | — | — |
| cue-review | 17.080× | 10.459× | — |
| last-bus | 2.498× | — | — |
| transfer-guide | 1.689× | — | — |
| departure-board | 47.771× | 47.773× | — |
| dispatch-log | 5.164× | — | — |
| display-preview | 1.269× | 7.722× | — |
| inspections | 11.872× | 20.948× | — |

## HTML

| Document | Keryx | Lovia | Svelte windowing + Marked | Flowdown engine | Flowdown blocks + Marked |
| --- | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 1.587× | 2.228× | 2.671× | — | 1.779× |
| table-500 | 22.226× | 27.938× | 22.622× | — | 21.733× |
| table-random-200 | 19.136× | 25.182× | 18.328× | — | 21.094× |
| plain-long | 13.125× | 18.001× | 18.679× | — | 12.944× |
| rich-long | 23.039× | 24.741× | 23.276× | — | 23.028× |
| fence-long | 3.409× | 4.911× | 4.474× | 3.639× | 3.553× |
| late-defs | — | 2.106× | 1.552× | — | 1.040× |
| short-paragraphs | 1.247× | 2.473× | 2.598× | — | 1.661× |
| cue-review | 11.349× | 14.420× | 14.673× | — | 11.039× |
| last-bus | 1.754× | 3.334× | 2.008× | — | 2.784× |
| transfer-guide | — | 5.293× | 1.256× | — | 4.813× |
| departure-board | 17.878× | 21.583× | 19.202× | — | 21.970× |
| dispatch-log | 1.824× | 3.029× | 2.708× | — | 1.879× |
| display-preview | 2.640× | 3.405× | 6.365× | — | 2.200× |
| inspections | 14.808× | 20.223× | 13.756× | — | 13.097× |

Raw samples and mismatch counts are in [field.json](field.json), [extra.json](extra.json) and [flowdown.json](flowdown.json). Rebuild with `npm run bench:snapshots`. Recheck existing samples with `npm run bench:cross` after building the library.
