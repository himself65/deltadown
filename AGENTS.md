# Working with deltadown

## Integrating into a consumer

1. Identify the existing Markdown engine, version and stream boundary. This package targets stock Marked 18.1.2. If the application uses another grammar, report the mismatch before changing engines.
2. Follow the [README](README.md#try-it) to install a tested archive during the private preview. Never guess an npm package when the repository or tarball is unavailable.
3. Use one stream per message. Choose `write(delta)` for tokens, `update(fullSource)` for snapshots, or `new Marked(stream.extension).parse(fullSource)` for HTML. Keep existing HTML sanitization. Do not mutate shared child tokens.
4. Replay identical chunks before and after. Check the complete token graph including `links` at every prefix, plus exact HTML for HTML consumers. Compare warm runs of the same output contract. Report slower cases, fallback counts and what the timing excludes.

## Editing this repository

| Path | Responsibility |
| --- | --- |
| `src/index.ts`, `types.ts` | Stream lifetime, normalization, recovery, public contract |
| `src/boundaries.ts`, `references.ts`, `snapshot.ts` | Stable cuts, link context, value and reference reuse |
| `src/table.ts`, `inline.ts`, `literals.ts`, `list.ts`, `spans.ts`, `link-run.ts` | Conservative fast paths |
| `src/hook.ts`, `render.ts` | Marked integration, delegation and HTML fragment reuse |
| `packages/react/` | `@deltadown/react`, with its own manifest, lockfile and tests |
| `fixtures/` | Shared deterministic inputs for Node and browser |
| `demo/src/engine/` | Worker, timing and parity checks |
| `test/`, `e2e/` | Package-level differential tests and browser workflows |
| `proofs/` | Lean models, checked theorems and executable vectors |
| `bench/`, `results/` | Reproduction scripts and recorded historical results |
| `bench/website/` | Comparison with other libraries, for the website |
| `docs/` | The website: first page, documentation, playground |

Use npm with the committed lockfile. Run `npm ci`, then `npm test` for a focused edit. `npm run check` adds Biome, TypeScript and Playwright. Install Chromium once via `npx playwright install chromium`.

- Preserve previous snapshots, per-stream isolation and the full-prefix contract. A new fast path needs tests that hit the path and tests that invalidate it. Keep the changed prefix small enough to read in a regression test.
- For grammar changes run `npm run test:extended`, `npm run test:specs` and the relevant [proofs](proofs/README.md). `npm run test:stress` is the long randomized suite. Model changes require updating the executable comparison and documenting assumptions.
- Use `npm run test:package` for exports and packaging. Keep React and browser-only code outside the runtime library. Generate declarations from TypeScript.
- Use synthetic or public data only. See [BENCHMARK.md](BENCHMARK.md) before touching recorded results. Do not replace a multi-round dataset with smoke results.
- For library changes add a [changeset](RELEASING.md). A local check or merge does not authorize staging on npm, publishing, deploying the demo or changing repository visibility.
