# Streaming an AI answer across JavaScript engines

[简体中文](streaming-engines.zh-CN.md) · [Paired samples](streaming-engines.json) · [Runner](../bench/engines/README.md) · [CI run](https://github.com/himself65/deltadown/actions/runs/52191064039)

**The parser took 19.4–32.6% less time across six synthetic answer replays.** The largest gains came when a snapshot replaced provisional text in a list or a citation. Short updates can still get slower. For example, V8 took 5.8% longer at p95 when appending chunks to the repair example.

This compares deltadown [87242ab](https://github.com/himself65/deltadown/tree/87242ab) with [a7ce955](https://github.com/himself65/deltadown/tree/a7ce955) on 2026-12-27, both using Marked 18.4.4. The timer covers creating a stream and producing tokens. For the separate React and DOM comparison, see the [rendering benchmark](../../../bench/website/README.md).

## How much time did the six answers take?

Each number is the sum of six median replay times in milliseconds. Each row compares revisions on one runner. The machines differ across rows.

| Runtime | Version or OS | Before | After | Elapsed change |
| --- | --- | ---: | ---: | ---: |
| JavaScriptCore | 26.7.3 | 3.357 | 2.262 | −32.6% |
| Hermes Release | 260318099.0.5 | 12.619 | 9.515 | −24.6% |
| Node V8 | v26.15.0 | 5.838 | 4.705 | −19.4% |
| Playwright WebKit | 27.2 | 1.926 | 1.459 | −24.2% |
| Playwright Firefox | 162.0.1 | 4.023 | 3.102 | −22.9% |

V8 allocated about 1.90 MB before and 1.52 MB after, a 20.1% decrease using unrounded totals. This includes temporary objects, stream creation and measurement overhead. It says nothing about retained heap or allocations on another engine.

## Which input resembles your application?

- Use `write` when the source only grows. The three replies below contain 199 fragments in all. Use `update` for a complete snapshot that may revise a temporary closing delimiter. The same replies produce 317 snapshots, including unchanged ones.
- `mixed` combines English and Chinese, tags and Markdown. `finance` combines a table, lists and references. `fixed` exercises repairs to formatted lists and HTML. The final five rows are additional targeted cases. They do not enter the total above.
- For each row, 12 paired batches ran after warmup, alternating the order of the two versions. The table gives the median of the paired percentage changes. Negative values mean less time.

| Replay | JSC | Hermes | V8 | WebKit | Firefox |
| --- | ---: | ---: | ---: | ---: | ---: |
| write-mixed | −32.8% | −24.2% | −24.8% | −21.5% | −21.4% |
| write-finance | −30.0% | −26.9% | −26.5% | −33.2% | −32.2% |
| write-fixed | −34.8% | −21.4% | −19.1% | −30.2% | −12.2% |
| update-mixed | −31.9% | −19.9% | −17.1% | −26.6% | −23.9% |
| update-finance | −44.6% | −36.7% | −27.2% | −31.3% | −36.4% |
| update-fixed | −12.3% | −11.1% | −7.0% | −12.7% | −12.2% |
| mixed | −3.5% | −11.1% | −11.4% | −11.7% | −12.2% |
| lists | −45.0% | −31.4% | −35.3% | −39.4% | −39.0% |
| table | −8.3% | −10.9% | +2.4% | −13.6% | −15.7% |
| edits | −32.9% | −49.2% | −62.7% | −39.2% | −55.6% |
| prose | −8.8% | −4.4% | −12.3% | −15.0% | −5.8% |

## Can individual writes get slower?

Yes. In the short `mixed` stress case, the latency and the total can move in different directions. Below, each latency cell shows **p95 / p99**. Each side contributed at least 1,000 updates per sample. For each of eight pairs we calculated the change in nearest-rank quantiles, then took the median change. The browser jobs only timed batches because the clock may be too coarse for one write. V8 allocation used 12 separate pairs of ten replays per arm.

| Replay | JSC | Hermes | V8 | V8 allocated bytes |
| --- | ---: | ---: | ---: | ---: |
| write-mixed | −12.2% / −25.1% | −17.2% / −2.7% | −18.2% / −22.6% | −23.5% |
| write-finance | −26.3% / −13.3% | −5.5% / −3.5% | −9.0% / −6.8% | −22.6% |
| write-fixed | −39.8% / 0.0% | −7.8% / +2.3% | +5.8% / −0.5% | −19.3% |
| update-mixed | −29.2% / −42.5% | −23.6% / −14.9% | −23.3% / −35.1% | −17.6% |
| update-finance | −31.9% / −68.2% | −27.4% / −59.5% | −33.6% / −41.9% | −29.1% |
| update-fixed | −3.5% / −0.4% | +1.9% / −2.4% | −0.3% / +1.4% | −10.1% |
| mixed | −2.5% / −5.5% | −2.2% / −6.3% | +0.5% / −6.4% | −12.3% |
| lists | −42.2% / −37.5% | −25.0% / −22.6% | −13.3% / −6.7% | −34.3% |
| table | −11.5% / −17.6% | −16.7% / −0.3% | −19.9% / −11.5% | −4.7% |
| edits | −47.3% / −11.5% | −75.8% / −14.6% | −64.6% / −24.0% | −46.1% |
| prose | 0.0% / +4.1% | −4.1% / −4.8% | −6.3% / −3.6% | −14.4% |

## What reaches the screen?

The JavaScriptCore shell and Playwright WebKit are separate environments. Neither measures Safari on an iPhone. A release Hermes process also leaves out the React Native renderer.

A separate plain-text simulator experiment compared the earlier revisions `09553a2` and `b974e05`. The median of three application commit p95 values changed from 3.489 to 3.396 ms on iOS and from 71.642 to 81.418 ms on Android. The iOS display callback stayed near 16.68 ms. Host load varied sharply. These timings stop at the application callback and cannot establish a device frame-rate gain.

The last change handles a list split just before or after a bullet. On that boundary the block lexer read 9 instead of 51 UTF-16 units. In a separate comparison of `b974e05` with `a7ce955`, the release Hermes repair replay reduced p95 by 4.3% over 36 pairs including view construction and JSON serialization. This did not remeasure native layout or screen presentation.

## Reproduce the comparison

At the measured revision, use Node 26 and run these commands from the repository root. See the [engine guide](../bench/engines/README.md) for the other hosts.

```sh
npm ci
npm run test:engines -w deltadown -- node 87242ab
```

Both versions passed the gate on each host. It checks complete tokens including links, HTML and old snapshots after reset, against fresh Marked with the same configuration, on 815 prefixes per revision. The [Lean models](../proofs/README.md) establish replay properties under stated grammar assumptions. Timing and JavaScript object identity require runtime measurements.

For a deployment, check `createIncrementalLexer().incremental` in the actual bundle. At this revision Marked 18.4.3 and 18.4.4 use the fast paths. Other Marked 18 releases, including 18.1.2, use full lexing for compatibility.
