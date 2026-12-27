# Full-source results by output contract

Every update receives the complete source so far. A document qualifies only when every token graph including links, or every complete HTML string, matches stock Marked. Each speedup is the median of twelve paired control times divided by our time. Ratios below one favor the control. A dash excludes the entire document for that control.

Node v26.15.1 · Apple M5 Max · Marked 18.1.2 · 1267 synthetic prefixes. Natural GC is included. Full HTML includes counting UTF-8 bytes. These are separate timed pairs, so the ratios cannot rank the controls against one another.

[HaarNess](../bench/baselines/projection.md) · [Duya and Keryx](../bench/baselines/extra.md) · [Flowdown](../bench/baselines/flowdown.md) · [Other controls](../bench/baselines/field.md) · [Append benchmarks](README.md)

Native Flowdown and the local composition with Marked use different parsing and serialization rules. Their coverage is shown separately. The Duya adapter removes its CJK plugin for stock GFM. OpenTUI is its earlier Marked-based revision. HaarNess is measured with both an empty cache per stream and its usual shared cache across repetitions.

| Output | Control | Exact prefixes | Eligible documents | Wins | Minimum |
| --- | --- | ---: | ---: | ---: | ---: |
| Tokens | Duya, stock GFM | 1267/1267 | 15/15 | 15/15 | 1.666× |
| Tokens | Svelte windowing | 704/1267 | 7/15 | 7/7 | 8.657× |
| Tokens | OpenTUI snapshot | 0/1267 | 0/15 | — | — |
| HTML | HaarNess, shared cache | 1267/1267 | 15/15 | 15/15 | 1.312× |
| HTML | HaarNess, empty cache | 1267/1267 | 15/15 | 15/15 | 1.699× |
| HTML | Keryx | 1174/1267 | 13/15 | 13/13 | 1.209× |
| HTML | Lovia | 1267/1267 | 15/15 | 15/15 | 2.126× |
| HTML | Svelte windowing + Marked | 1267/1267 | 15/15 | 15/15 | 1.287× |
| HTML | Flowdown engine | 478/1267 | 1/15 | 1/1 | 3.247× |
| HTML | Flowdown blocks + Marked | 1267/1267 | 15/15 | 15/15 | 1.292× |

## Tokens

| Document | Duya, stock GFM | Svelte windowing | OpenTUI snapshot |
| --- | ---: | ---: | ---: |
| mixed-gfm | 3.957× | — | — |
| table-500 | 63.793× | 61.573× | — |
| table-random-200 | 48.368× | — | — |
| plain-long | 19.813× | 19.561× | — |
| rich-long | 43.544× | 36.743× | — |
| fence-long | 5.277× | — | — |
| late-defs | 2.292× | — | — |
| short-paragraphs | 3.920× | — | — |
| cue-review | 15.955× | 16.844× | — |
| last-bus | 2.832× | — | — |
| transfer-guide | 1.666× | — | — |
| departure-board | 48.022× | 52.956× | — |
| dispatch-log | 4.419× | — | — |
| display-preview | 4.953× | 8.657× | — |
| inspections | 18.512× | 20.384× | — |

## HTML

| Document | HaarNess, shared cache | HaarNess, empty cache | Keryx | Lovia | Svelte windowing + Marked | Flowdown engine | Flowdown blocks + Marked |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| mixed-gfm | 2.364× | 1.995× | 1.832× | 2.355× | 2.893× | — | 1.827× |
| table-500 | 28.425× | 28.385× | 24.363× | 28.723× | 22.407× | — | 21.738× |
| table-random-200 | 23.765× | 28.784× | 19.160× | 24.511× | 20.351× | — | 22.091× |
| plain-long | 13.065× | 13.189× | 13.779× | 16.304× | 13.218× | — | 16.377× |
| rich-long | 19.201× | 25.498× | 23.659× | 21.826× | 23.805× | — | 23.606× |
| fence-long | 1.312× | 4.174× | 4.229× | 4.230× | 3.922× | 3.247× | 4.121× |
| late-defs | 2.055× | 1.699× | — | 2.211× | 1.656× | — | 1.292× |
| short-paragraphs | 1.733× | 1.999× | 1.209× | 2.126× | 2.381× | — | 1.688× |
| cue-review | 11.702× | 12.853× | 11.001× | 13.909× | 11.653× | — | 12.421× |
| last-bus | 2.611× | 2.508× | 2.015× | 2.753× | 1.644× | — | 1.890× |
| transfer-guide | 5.462× | 6.233× | — | 4.682× | 1.287× | — | 5.341× |
| departure-board | 24.818× | 27.460× | 16.641× | 21.223× | 19.039× | — | 25.581× |
| dispatch-log | 3.233× | 2.761× | 1.607× | 2.991× | 2.711× | — | 1.769× |
| display-preview | 2.907× | 3.857× | 2.247× | 3.522× | 6.678× | — | 2.280× |
| inspections | 17.408× | 15.403× | 12.831× | 21.045× | 15.383× | — | 15.844× |

Raw samples and mismatch counts are in [field.json](field.json), [extra.json](extra.json) [flowdown.json](flowdown.json) and [projection.json](projection.json). Rebuild with `npm run bench:snapshots`. Recheck existing samples with `npm run bench:cross` after building the library.
