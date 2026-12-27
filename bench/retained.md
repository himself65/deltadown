# Retained heap and block lexer work

[Report](../results/retained.md) · [Raw samples](../results/retained.json) · [Driver](retained.mjs)

This regression check asks how much memory remains live when a consumer keeps the stream and its latest output, and how often block lexing revisits text. It compares the [pre-fix revision](https://github.com/himself65/marked-incremental/tree/d8692f469b3d8fd7c40c1645153dc36fb2c92701), the current build and stock Marked 18.1.2.

## Reproduce

Use Node 26.15.1 and a full checkout containing `d8692f4`. Run from the repository root.

```sh
npm ci
npm run build:lib
node bench/baselines/previous.mjs --pre-fix
node bench/retained.mjs
```

The driver starts 24 child processes sequentially, then replaces the JSON and Markdown files. Use `node bench/retained.mjs --report` to validate the recorded driver, bundle and input fingerprints, check arithmetic and regenerate Markdown from existing samples. This replay does not measure or parse again. The recording cannot attest to the environment in which a sample was taken.

## Inputs and consumption

The eight synthetic ASCII documents each contain exactly 65,536 UTF-16 units and bytes. The generator extends the final label within its line so the last destination, list item, table row or code statement stays complete. Every engine sees 2,730 chunks of 24 units and one final chunk of 16 units. No boundary hints are supplied.

- A plain list, tight and loose checklists and a paragraph of consecutive links use `write(chunk)`. They exercise retention of earlier list items or links as the source grows.
- An open two-column table and an open JavaScript fence use `new Marked(stream.extension).parse(fullPrefix)`. These include HTML output, rendering caches and handling of a full source snapshot on every update.
- Two closed code fences contain a TypeScript index signature or a Python slice followed by a colon. The rest of each document is prose with strong emphasis. These `write` cases measure the effect of a possible definition marker inside earlier code on subsequent block lexing.

Stock Marked runs `marked.lexer(fullPrefix)` or `parse(fullPrefix)` for every update. Each parse stream has its own parser instance. The driver records the number of top-level tokens or UTF-8 HTML bytes after each update. All three ordered length sequences must have matching SHA-256 digests. This sanity check cannot detect different contents with identical lengths. After the heap sample, each incremental build must match the full final token graph, including links, by deep strict equality. Both parse cases also require exact final HTML. Other differential suites check complete intermediate outputs.

## Reading the measurements

Each child preloads its engine and prepares separate chunk strings via a UTF-8 buffer round trip. Chunks and observation buffers stay rooted throughout. The child forces GC twice and reads V8's `heapUsed`, creates the stream or parser and processes all updates without explicit GC. After the update loop returns, a global reference holds the stream, parser, latest output and full source where the caller maintains one. The child forces GC twice again and reports the difference in bytes. No history of outputs or full source prefixes is deliberately retained.

This single cold sample includes runtime initialization and caches. Retained JS heap excludes transient peak allocations and external buffers. The result can vary with V8, allocation patterns and GC. One document size alone cannot establish an asymptotic memory bound.

Block input amplification is `lexUnits / 65536`. The incremental counters measure total source passed into block lexer calls. Stock receives the sum of all prefix lengths by construction. Neither measure captures inline jobs, direct recognition, local scans, array copies or rendering. Raw samples include incremental table probe and inline counters. Reference recovery includes any selective rebinding.

Wall and process CPU measurements cover the loop, including prefix concatenation where required and reading each returned length. They exclude process startup, imports, stream and parser construction, forced collections and parity assertions. CPU may include concurrent runtime work. The order is always pre-fix, current, stock. These single cold runs diagnose large regressions. Use the separate repeated benchmarks for warmed speed comparisons.

## What the recorded inputs exercised

The list and link cases retained 27.98–46.05 MiB in the pre-fix build and 1.62–2.11 MiB in the current build. Their block input counts stayed identical. The table and fence dropped from 87.45 and 86.10 MiB to 2.21 and 0.87 MiB. Both parse streams still retained more than stock Marked (0.86 and 0.41 MiB). The incremental extension retains its token snapshot and rendering state in addition to the returned HTML.

Chunk placement matters for the code examples. In TypeScript, `]:` begins at zero-based offset 29, so the second update supplies both the marker and the closing fence. The pre-fix build entered reference recovery on 2,730 updates and sent 89,533,072 units to the block lexer. The current build recovered once and sent 48 units. In Python, the marker begins at offset 20 and the first update leaves the fence open. Both builds recovered once and sent 24 units. This Python schedule showed no reduction in block work. Other split positions may exercise different paths.
