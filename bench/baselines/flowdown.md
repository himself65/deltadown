# Flowdown HTML comparisons

[Published package 0.13.1](https://registry.npmjs.org/@localix-ai/flowdown/0.13.1) · [Document API](https://github.com/localixai/flowdown/blob/1a1bdbc1c19ecbb86d212914434cbb969047fb2a/packages/flowdown/src/document/index.ts) · [Engine](https://github.com/localixai/flowdown/blob/1a1bdbc1c19ecbb86d212914434cbb969047fb2a/packages/flowdown/src/engine/index.ts) · [HTML writer](https://github.com/localixai/flowdown/blob/1a1bdbc1c19ecbb86d212914434cbb969047fb2a/packages/flowdown/src/engine/html.ts) · [MIT](https://github.com/localixai/flowdown/blob/1a1bdbc1c19ecbb86d212914434cbb969047fb2a/LICENSE)

Run from the package root with Node 26.15.1 and `tar` on the path.

```sh
npm ci --ignore-scripts
npm run build:lib
node bench/flowdown.mjs --check
node bench/flowdown.mjs
```

The [adapter](flowdown.mjs) pins the npm archive for `@localix-ai/flowdown` and the source revision from its registry metadata. On each run it checks the archive's SHA-256 digest, downloads a fresh copy if needed, extracts the verified bytes into the ignored `bench/baselines/.flowdown/` directory and checks the MIT notice before importing any modules. The published JavaScript runs unchanged. No package scripts run during extraction.

## Compared outputs

Both controls use Flowdown's document API to split each full prefix into blocks. They call `document.update(source)` with the default `streaming: false` so the document leaves unfinished syntax as supplied. It still reuses unchanged block objects across updates. A per-stream `WeakMap` caches each block's HTML by identity. Each update joins all its fragments into one string. This is a local use of Flowdown's [custom rendering API](https://localix.ai/flowdown/docs/targets). The React and DOM renderers and their specialized table and fence handling are outside this comparison.

| Result key | Block handling | HTML writer |
| --- | --- | --- |
| `native` | `createDocument({ refs: true })` supplies each block with the document references it needs. | Flowdown's `toHtml(parse(block.source, { refs: block.refs }))` |
| `stock` | `createDocument()` keeps a document with reference definitions together for parsing. | Stock Marked 18.1.2 `marked.parse(block.source)` |

The second row measures a local composition with Marked. It cannot establish the speed of Flowdown's own Markdown parser.

## Equivalence and timing

The [driver](../flowdown.mjs) and [shared measurement code](../snapshot.mjs) compare the returned HTML string at every prefix with a fresh `marked.parse(source)`. The incremental extension must match every time. Each control qualifies for a ratio separately on each document. The audit compares strings exactly, including whitespace. With input `"x "`, Flowdown emits `"<p>x</p>\n"` and Marked emits `"<p>x </p>\n"`. Flowdown also inserts a newline between `<tbody>` and the first `<tr>`. These differences can disqualify a comparison even when the visible text looks the same.

On the [15 documents](../../fixtures/cases.ts), Flowdown's own engine matched 478 of 1,267 prefixes. Only `fence-long` matched at every prefix. The combination with Marked matched all 1,267. The `--check` command prints these counts and exits before timing or writing results.

The full command pairs each control separately with `new Marked(stream.extension)` parsing the same precomputed strings. Four warmups precede twelve measured rounds with alternating order and a fresh stream per sample. The timed loop includes parsing, cache lookups, assembly and the UTF-8 byte count of each complete result. Natural GC is included. Setup, the parity audit, sanitization, UI and transport are excluded.

`results/flowdown.json` records the environment and pinned sources, mismatch indices starting at zero, raw samples and summaries. Times are milliseconds. Summaries include median wall time and process CPU per stream and pooled nearest-rank p95 write latency. Only eligible pairs include `pairedSpeedup`, the median of control wall time divided by incremental wall time in each round, and `incrementalWins`, the number of rounds with a ratio above one.
