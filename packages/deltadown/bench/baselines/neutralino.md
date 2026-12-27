# Neutralino Python streaming HTML

[Upstream source](https://github.com/bigbatmanorg/neutralino-python/blob/f314d6009857a65a2ff5f99988c586a2d8557347/renderer/src/editors/streaming/markdown.ts) · [MIT](https://github.com/bigbatmanorg/neutralino-python/blob/f314d6009857a65a2ff5f99988c586a2d8557347/LICENSE) · [Dependency](https://github.com/bigbatmanorg/neutralino-python/blob/f314d6009857a65a2ff5f99988c586a2d8557347/package.json) · [Report](../../results/neutralino.md)

After `npm ci`, use `npm run bench:neutralino`. The [adapter](neutralino.mjs) fetches the original source and license, checks SHA-256 and loads the pinned TypeScript module without source changes on Node 26.15.1. The application pins Marked 18.4.0. Both benchmark arms use the same stock Marked 18.1.2.

Both arms take the same synthetic [chunks](../../fixtures/cases.ts) and output a complete HTML string for each prefix. The [driver](../neutralino.mjs) appends each delta to the candidate’s full-source string inside the timer and invokes the Marked extension. The control calls `MarkdownStreamer.append` and `update`, keeps the settled strings, and appends the newly rendered tail to that prefix on each update. It uses an identity sanitizer solely to compare raw HTML. No DOM, deferred final-message correction or sanitizer is timed. Production rendering still requires sanitization.

The [shared timer](../snapshot.mjs) includes accumulation and UTF-8 byte counting. Each document must match stock Marked at every update before its four warmups and twelve alternating measured pairs. Control fallbacks count mismatched raw source joins. After building, use `node bench/neutralino.mjs --check` for the audit alone and `node bench/neutralino.mjs --report` to replay the saved sample report with a fresh audit.
