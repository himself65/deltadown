# Unmodified package READMEs

[Report](../results/readmes.md) · [Recorded samples](../results/readmes.json) · [Driver](readmes.mjs) · [VectoJS source and license](baselines/vecto-hawk.md)

This comparison replays public documents shipped with packages installed by the [lockfile](https://github.com/himself65/deltadown/blob/d854db2ec79c30f193406b3b11f487429763cd85/package-lock.json). It measures complete Marked token snapshots, including the link dictionary. It excludes HTML, UI rendering, transport and text layout.

## Reproduce

Use a full checkout including P6 at `33aed7c` and Node 26.15.1. After installing dependencies, `npm run bench:readmes` runs the build, setup and timing steps together. To inspect the audit first, run these commands separately.

```sh
npm ci
npm run build
node bench/baselines/fetch-vecto-hawk.mjs
node bench/baselines/previous.mjs --p6
node bench/readmes.mjs --check
node bench/readmes.mjs
```

The setup command fetches pinned upstream sources and verifies their digests. The remaining commands work offline. `--check` audits every prefix without timing or writing files. Running without arguments replaces both result files. `node bench/readmes.mjs --report` checks the recorded build, input digests and schedules, repeats the parity audit and recomputes the report from the saved pairs without new timing.

## Selection and boundaries

- The ten English READMEs are from Marked, React, React DOM, TypeScript, Vite, Vitest, tsdown, Playwright, PostCSS and picomatch. An earlier correctness check used these documents at fixed chunk sizes. The seeded schedule and timing comparison are new.
- Biome 2.6.12 supplies a second group with its English README and all eleven bundled translations, including Chinese in both scripts, Japanese, Korean, Hindi and Cyrillic texts. The documents have closely related structure. The report keeps this family separate so its variants do not count as independent package workloads.
- All 22 files were selected before measuring either engine. The driver reads all 199,029 bytes as UTF-8 with no edits, preserving whitespace, HTML, badges and link definitions. The output stores measurements and metadata only. The driver's pinned manifest digest covers file names, package versions, byte sizes and SHA-256 digests.
- The [chunk generator](replies.mjs) restarts at seed 958134 for each file, targeting 80 UTF-16 code units. Sizes range from 40 to 120 units, with a possibly shorter final chunk. There are 2,190 writes. Neither engine receives boundary hints. A separate digest covers the entire ordered chunk schedule.

## Eligibility and measurement

The untimed audit includes P6 for comparing cumulative block lexer input and calls. P6 does not take part in timing. The audit compares all three engines with a fresh `marked.lexer(sourceSoFar)` on every write, then checks `end()` and revisits all earlier snapshots. An incorrect candidate output aborts the run. A VectoJS mismatch excludes the document from timing. The raw file records failing write numbers starting at one, cumulative UTF-16 offsets, token and link equality, end parity and any initially correct snapshots that later diverged.

Both streams use stock Marked 18.1.2. VectoJS uses the pinned main adapter. Each document has four warmup pairs and 16 measured pairs in one Node process. The first engine alternates on each round and across documents. A fresh stream is constructed before each timed run. Timers include appending the original deltas and consuming each returned list's length. They exclude input preparation, parity checks, stream construction and closing. Garbage collection is natural.

Wall and process CPU measurements cover all writes of one stream. CPU can include concurrent runtime work. The report uses medians for stream totals, pooled nearest-rank p95 for individual writes and the median of within-pair wall ratios for speedups. The JSON stores all times in milliseconds. Short streams can be sensitive to timer overhead and scheduling. Separate sessions may give different results.

The recovery column counts our cross-block reference recovery writes, including selective rebinding, and VectoJS writes with an active degradation reason. These events have different scopes and do not measure cost directly. The JSON also records the candidate's full-source block calls and VectoJS reason counts.
