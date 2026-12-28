# Package documentation beyond READMEs

[Input loader](other-docs.mjs) · [Lockfile](https://github.com/himself65/deltadown/blob/d854db2ec79c30f193406b3b11f487429763cd85/package-lock.json) · [Chunk generator](replies.mjs) · [Earlier README sets](readmes.md) and [additional READMEs](unseen.md)

The question is whether gains on the two README sets carry over to other Markdown files. An independent selection pass used file names, sizes and package metadata before running any lexer on this set. It fixed the inputs and schedules without seeing their correctness or timing results. Keep all failures in the report. Once results guide implementation changes, treat these files as regression tests.

## Reproduce the inputs

With Node 26.15.1, run the following from the repository root.

```sh
npm ci --ignore-scripts
node bench/other-docs.mjs
```

The second command works offline. It checks installed versions, exact UTF-8 round trips and two SHA-256 digests, then prints the manifest, target sizes, seeds and write counts. It requires no library build and runs no lexer. Each manifest entry identifies an unedited file under `node_modules/<name>/<file>` with its package version, byte length and SHA-256. The lockfile pins the public npm archives and their integrity values.

## Selection rule

1. Use non-optional, top-level packages in the lockfile, including scoped packages. Recursively enumerate Markdown files inside each package, skipping nested `node_modules`. Match the `.md` suffix case-insensitively and exclude names beginning with `README.` or `LICENSE.` in any case. Keep complete files from 1,200 through 22,000 bytes.
2. Group by the package's repository URL or repository string. Sort each group by byte count. Of 31 eligible files across seven repositories, 21 came from Playwright. To limit the weight of one project, take all files in groups of at most four and otherwise use zero-based ranks `round(i * (n - 1) / 3)` for `i = 0, 1, 2, 3`. For Playwright these are 0, 7, 13 and 20.
3. Sort the selected files by increasing byte count. There were no size ties. Freeze these paths in the loader so local extra files cannot alter the sample. The 14 documents from ten packages total 75,113 bytes (74,987 UTF-16 units), ranging from 1,294 to 16,879 bytes. They include changelogs, security policies, a manual page, migration guidance and agent instructions.
4. Compare document SHA-256 values with the 22 files in the [first manifest](../results/readmes.json) and 19 in the [second](../results/unseen.json). All 14 digests are distinct and absent from both prior sets. Five of seven upstream repositories contributed earlier READMEs. Related changelogs and policy templates may share passages. This sample measures developer documentation drawn from one dependency tree.

## Chunk schedules

Restart the seeded splitter for each file. Pass the same ordered chunks to each implementation under Marked 18.1.2. Each chunk spans half to one and a half times the target in UTF-16 units. The last chunk may be shorter. No parser supplies boundary information.

| Target units | Seed | Writes | Shortest stream |
| ---: | ---: | ---: | ---: |
| 16 | 79101 | 4,680 | 81 |
| 80 | 79102 | 940 | 17 |
| 192 | 79103 | 375 | 6 |

The 42 streams have 5,995 writes and 5,891 distinct document and offset pairs. The three schedules reuse the same files. Target and seed vary together, and short streams give especially noisy latency estimates. Report timing only for controls that pass the full-prefix audit on that stream.

The ordered manifest hashes to `784b03722f9fb0b79620f4da478919c3a33bb1c2186b5e370d6a80306e927570`. The complete schedule array, indexed by target, document and write, hashes to `5a365005fdb184c4ea5d637ba2bad8ff4441ea0a0dd04f8d25c9b5ae5680653b`. Both use SHA-256 over UTF-8 encoded `JSON.stringify` output without added whitespace.

## Reproduce the measurements

Use a checkout containing P6 at `33aed7c`. Run `npm ci` and `npm run bench:other` to build the engines, audit each prefix and produce [the results](../results/other-docs.md) and [raw samples](../results/other-docs.json). After setup, `node bench/unseen.mjs --other --check` audits without timing. Use `node bench/unseen.mjs --other --report` to verify stored samples and regenerate the report. The [driver](unseen.mjs) shares the README suite's [eligibility and timing protocol](unseen.md#eligibility-and-timing), including six warmups, twelve measured rounds and a separate eligibility decision for each control.
