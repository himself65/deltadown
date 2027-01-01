# Streaming across engines

Run these from the repository root after `pnpm install`. Pick a revision with the same stream API and the same Marked grammar support. The PR workflow uses its base SHA. The default local base is HEAD, which gives an A/A noise check in a clean checkout.

```sh
pnpm --filter deltadown run test:engines node 87242ab
pnpm exec playwright install firefox webkit
pnpm --filter deltadown run test:engines firefox 87242ab
pnpm --filter deltadown run test:engines webkit 87242ab
# Apple Silicon Mac with Xcode command-line tools
pnpm --filter deltadown run test:engines jsc 87242ab
pnpm --filter deltadown run test:engines hermes 87242ab
```

The runner bundles both revisions from source with Vite, one installed Marked peer and the same ES2020 target. It reads the reference source from local Git. The Hermes job downloads the matching public compiler and release VM archives, verifies their checksums and builds a small JSI host. The `jsc` job uses the macOS shell. Playwright tests its builds of Firefox and WebKit. Neither the shell nor Playwright measures Safari on a phone.

The six streams in [streams.json](streams.json) reproduce the synthetic append and snapshot workloads from the earlier paired replay at `10b89c2`. They cover 199 appended chunks and 317 snapshots, including identical successive inputs. Eight additional patterns exercise bilingual text, a split stock tag, closed and unfinished references, table exits, sibling items, rewritten snapshots, tasks with bold text in the middle or at the start, long snapshots and long formatted prose. The new snapshot inputs grow by 16 UTF-16 code units for tasks and 24 for prose. For each revision the gate checks the active fast path, every token graph including links, HTML and old tokens after reset against fresh parsing with that revision's grammar. The candidate also has deterministic limits on block lexer input and must keep a completed table across a label edit. Appending to the final formatted task must keep the first item and can only send the final line back to the block lexer. An edit to the final label in a plain tight list must keep the previous sibling and re-read only the changed line. A failure in the candidate stops the job. A baseline that fails these parity checks or lacks the active grammar is marked unavailable. Its timings are omitted.

Two further checks compare every saved token graph with a fresh Marked parse. Moving the closing `**` after a blank line must preserve the preceding paragraph and send at most the revised label to the block lexer. A plain header arriving in two chunks, starting with `|`, must remain a paragraph with no block lexer calls. The delimiter row must trigger one pass over both lines and produce a table.

Inline checks exercise split Unicode phrases and a list label with one provisional closing star. Both must keep old snapshots and avoid direct inline calls. With single tildes disabled and CJK URL boundaries enabled, appending after a sentence-ending URL must preserve the link. Editing the last literal tag must preserve a complete earlier pair. The checks compare the old and new token graphs against fresh parsing after the edit.

Timing covers creating a stream and producing tokens. It excludes the full-reference checks, HTML rendering, UI, startup and network. Each case has four small warmup pairs and four calibration pairs, followed by twelve measured pairs. All three phases alternate ABBA order. Both revisions run the same number of streams. Calibration targets 100 ms for the faster arm, capped at 2,048 streams per batch. The head-only work checks run after timing. The table shows separate medians and the median paired percent change. Negative changes are faster. A median slowdown above 10% in a case where the head loses at least nine pairs produces a warning for review. Shared runners make small timing changes unreliable.

On hosts with high-resolution clocks, eight separate pairs each time at least 1,000 writes per arm. The reported p95 and p99 are medians of the eight nearest-rank quantiles in microseconds. The browser jobs only time batches. Set `ENGINE_OUT` to a JSON file path to keep the paired samples and counters. Inspect changes per case and per engine. The jobs use different machines, so their absolute numbers cannot rank engines.

When available, the Node job reports V8 cumulative allocation deltas separately from timing. Each of 12 pairs uses ten replays per arm. The counters include short-lived objects, harness overhead and engine activity. They do not measure retained heap, RSS or allocation on another engine.
