# MangoStudio on Marked 18.1.2

[Source](https://github.com/juliopolycarpo/mangostudio/blob/efa9a74c04bb84a2e6b3748d51c30731f1801dd3/apps/frontend/src/lib/markdown-blocks.ts) · [Dependency](https://github.com/juliopolycarpo/mangostudio/blob/efa9a74c04bb84a2e6b3748d51c30731f1801dd3/apps/frontend/package.json) · [MIT](https://github.com/juliopolycarpo/mangostudio/blob/efa9a74c04bb84a2e6b3748d51c30731f1801dd3/LICENSE) · [Report](../../results/mango.md)

Run `npm run bench:mango` after `npm ci` on Node 26.15.1. The [adapter](mango.mjs) fetches the original TypeScript file and license into an ignored folder, verifies both SHA-256 digests and imports the source unchanged. The upstream package declares Marked `^18.4.0`. This experiment ports the implementation to the same 18.1.2 used by every control. It measures the lexer and renderer in isolation. No DOM update, syntax highlighting, sanitation or browser application work is included.

The [driver](../mango.mjs) replays each complete source prefix. Each engine receives its own fresh instance per stream. Four warmups precede twelve alternating measured pairs per document and output. The [shared timer](../snapshot.mjs) counts the full UTF-8 bytes of HTML or consumes the length of the token array. A mismatch at any write disqualifies that output on the whole document. The token audit also checks all old snapshots again after the last write.

* HTML uses upstream `IncrementalBlockRenderer.render` on the result of `IncrementalLexer.update`, joining the HTML fragments in order.
* The token adapter copies the returned array and attaches a null-prototype dictionary from upstream `definitionsOf`. Both operations are timed. Neither the input nor the return value owned by MangoStudio is modified.
* The payload-only diagnostic measures the same upstream lexer with no array copy or links reconstruction. Our arm still returns the complete graph. This gives the unadapted lexer a separate measurement and does not count toward a full-output ranking.

After building, `node bench/mango.mjs --check` audits without timing. `node bench/mango.mjs --report` verifies versions of the inputs, library and upstream revision and recomputes the parity audit against saved samples.
