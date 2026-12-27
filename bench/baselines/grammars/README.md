# Controls with other output contracts

[engines.mjs](engines.mjs) runs four adapters using the packages pinned by this directory's [npm lockfile](package-lock.json). Keep these results separate from the Marked 18.1.2 token comparison. Each control uses its own grammar and produces a different kind of output. A matching count or digest cannot establish Marked token or HTML parity.

## Measure and replay

Run `npm run bench:grammars` from the repository root for a clean, isolated install and a new [measurement](../../grammars.mjs). The [results](../../../results/grammars.md) show total wall and CPU, p95 update latency and close time. To replay the [recording](../../../results/grammars.json) without timing, build the library with `npm run build:lib`, run `npm ci --ignore-scripts --prefix bench/baselines/grammars`, then `node bench/grammars.mjs --report`. This check is independent of `bench:verify` and fingerprints the isolated lockfile. A clean install uses the locked package integrity values.

Before timing, the driver compares each candidate prefix with stock Marked 18.1.2 including links, HTML and saved token snapshots. It records the writes where MD4C HTML differs. For ASTs and event streams it checks shapes and counts only. It makes no semantic equivalence claim for these outputs. The six engines take each starting position twice in the twelve measured rounds. Each round constructs a new stream outside timing and consumes its output count after every write and close.

## Run a smoke check

From the repository root, use Node 26.15.1. Install the isolated dependencies once. The check uses the [synthetic cases](../../../fixtures/cases.ts) and records no timings.

```sh
npm ci --ignore-scripts --prefix bench/baselines/grammars
node --input-type=module <<'JS'
import assert from 'node:assert/strict';
import { cases } from './fixtures/cases.ts';
import { engines } from './bench/baselines/grammars/engines.mjs';

for (const [name, create] of Object.entries(engines)) {
  let writes = 0;
  for (const { id, chunks } of cases()) {
    const stream = create();
    function check(count) {
      const value = stream.output();
      const expected = name === 'streaming'
        ? value.starts + value.ends + value.texts + value.attributes
        : name === 'md4c' ? value.length : value.children.length;
      assert.equal(count, expected, id);
      assert.ok(Number.isSafeInteger(count) && count >= 0, id);
    }
    for (const chunk of chunks) {
      check(stream.write(chunk));
      writes++;
    }
    check(stream.end());
    assert.ok(JSON.stringify(stream.output()).length > 0, id);
  }
  console.log(name, writes);
}
JS
```

Each adapter receives 1,267 writes across 15 documents. This checks the API and that final output can be serialized. It does not check the rendered meaning of any document.

## Interface

Importing the module waits for Wasm initialization. Each factory creates one independent stream. Call synchronous `write(delta)` with each original JavaScript string chunk in order, then `end()` once. Both return the current count. The count consumes the result cheaply and can decrease when a parser revises its output. Use `output()` outside timing to obtain the latest result for inspection. Treat the result as read-only.

| Factory | Operations | Returned count | `output()` |
| --- | --- | --- | --- |
| `incremark` | Incremark with `MicromarkAstBuilder`, micromark 4.0.3 | Current top-level child count | mdast root |
| `incremarkDefault` | Incremark's default Marked builder, Marked 17.0.6 | Current top-level child count | mdast root |
| `streaming` | streaming-markdown with a counting renderer | Cumulative renderer callback count | Copy of six counters |
| `md4c` | markdown-wasm parses and renders the complete prefix on each write | Current HTML length in UTF-16 units | HTML string |

Both Incremark factories enable `gfm: true`. Each write uses the `ast` returned by `append`, including completed and pending blocks. Closing uses the `ast` from `finalize`. The adapter omits the separate update metadata, definition maps and footnote order. The default builder resolves Marked from this isolated install.

The streaming renderer counts token starts, token ends, text callbacks and attribute assignments. It also accumulates the UTF-16 lengths of text and attribute values. It discards payloads without building a tree, HTML or DOM. `parser_end` flushes pending text. Open tokens may remain unmatched, and callback counts depend on chunk boundaries.

The MD4C adapter appends to the source inside `write`. Its work includes encoding to UTF-8, parsing, rendering and decoding HTML back to a JavaScript string. The flags enable tables, strikethrough, tasks and permissive URL, email and WWW autolinks. Whitespace collapsing and permissive ATX headings stay off. The published API has no switch to suppress generated heading anchors, so they remain in the HTML. Closing just returns the last length.

## Sources and licenses

The lockfile pins package archives and integrity values. Each of the three direct dependencies ships under MIT.

- [@incremark/core 1.0.2](https://www.npmjs.com/package/@incremark/core/v/1.0.2) · [source](https://github.com/kingshuaishuai/incremark) · `LICENSE`
- [streaming-markdown 0.2.15](https://www.npmjs.com/package/streaming-markdown/v/0.2.15) · [source](https://github.com/thetarnav/streaming-markdown) · `license`
- [markdown-wasm 1.2.0](https://www.npmjs.com/package/markdown-wasm/v/1.2.0) · [source](https://github.com/rsms/markdown-wasm) · [MD4C upstream](https://github.com/mity/md4c) · `LICENSE`
