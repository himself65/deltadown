# Working with deltadown

## Integrating into a consumer

1. Identify the existing Markdown engine, version and stream boundary. This package targets stock Marked 18, and is fast with the versions in `packages/deltadown/src/versions.ts`. If the application uses another grammar, report the mismatch before changing engines.
2. Install the packages as the [README](README.md#install) says. Do not guess other package names on npm.
3. Use one stream per message. Choose `write(delta)` for tokens, `update(fullSource)` for snapshots, or `new Marked(stream.extension).parse(fullSource)` for HTML. Keep existing HTML sanitization. Do not mutate shared child tokens.
4. Replay identical chunks before and after. Check the complete token graph including `links` at every prefix, plus exact HTML for HTML consumers. Compare warm runs of the same output contract. Report slower cases, fallback counts and what the timing excludes.

## Editing this repository

| Path | Responsibility |
| --- | --- |
| `packages/deltadown/` | The library. Paths without a folder below are in here |
| `src/versions.ts`, `complete.ts` | Which versions of Marked get the fast paths, and the stream for all others |
| `src/index.ts`, `types.ts`, `eager.ts` | Public contract. Node.js and React Native get `eager` |
| `src/stream.ts`, `engine.ts` | Loads the fast paths in the background and changes to them between two writes |
| `src/small.ts` | The stream until then. What it imports is in the first download, so keep fast paths out of it |
| `src/fast.ts` | The stream with all fast paths: normalization, recovery, open blocks |
| `src/boundaries.ts`, `resume.ts`, `references.ts`, `snapshot.ts` | Stable cuts, link context, value and reference reuse |
| `src/blocks.ts`, `table.ts`, `inline.ts`, `literals.ts`, `list.ts`, `spans.ts`, `link-run.ts` | Conservative fast paths |
| `src/hook.ts`, `render.ts` | Marked integration, delegation and HTML fragment reuse |
| `src/view/` | `deltadown/view`: what to draw, shared by all framework packages. Keep it free of frameworks and of the DOM |
| `packages/react/` | `@deltadown/react` |
| `packages/react-native/` | `@deltadown/react-native`, on top of `deltadown/view`. Its tests draw a stand-in for React Native |
| `packages/dom/` | `@deltadown/dom`, for vanilla JavaScript |
| `packages/{vue,svelte,solid,angular}/` | Thin packages on top of `deltadown/view`. All run `test/conformance.ts` |
| `fixtures/` | Shared deterministic inputs for Node and browser |
| `apps/demo/` | Browser demo and its Playwright tests in `e2e/` |
| `apps/demo/src/engine/` | Worker, timing and parity checks |
| `test/` | Package-level differential tests |
| `proofs/` | Lean models, checked theorems and executable vectors |
| `bench/`, `results/` | Reproduction scripts and recorded historical results |
| `/bench/website/` | Comparison with other libraries, for the website |
| `apps/website/` | The website: first page, documentation, playground |

This is a monorepo with pnpm workspaces and one lockfile: `packages/*` is published, `apps/*` is not. Use Node.js 26 (`.nvmrc`). pnpm 10 or newer switches to the version in `package.json` by itself. Run `pnpm install`, then `pnpm test` for a focused edit. `pnpm run check` adds Biome (format, imports, accessibility), Oxlint with the strictest type-aware rules, TypeScript (`tsrs`) and Playwright. A rule is only disabled on a line, with the reason. Install Chromium once via `pnpm exec playwright install chromium`.

- Preserve previous snapshots, per-stream isolation and the full-prefix contract. A new fast path needs tests that hit the path and tests that invalidate it. Keep the changed prefix small enough to read in a regression test.
- The scripts for the library alone, such as `test:extended`, `test:proofs` and `bench:*`, run in `packages/deltadown`.
- For grammar changes run `pnpm run test:extended`, `pnpm run test:specs` and the relevant [proofs](packages/deltadown/proofs/README.md). `pnpm run test:stress` is the long randomized suite. Model changes require updating the executable comparison and documenting assumptions.
- `pnpm run test:versions` compares the package with every published Marked 18.
- Use `pnpm run test:package` for exports and packaging. Keep React and browser-only code outside the runtime library. Generate declarations from TypeScript.
- Use synthetic or public data only. See [BENCHMARK.md](packages/deltadown/BENCHMARK.md) before touching recorded results. Do not replace a multi-round dataset with smoke results.
- One commit does one thing. Write its subject as `lexer: resume text at word boundaries`: a scope, then a verb in lowercase, at most 50 characters. The body says what changes and why, in lines of at most 72 characters. The title of a pull request follows the subject. `scripts/check-commits.mjs` has the scopes, and CI runs it.
- For library changes add a [changeset](RELEASING.md). A local check or merge does not authorize approving a release, publishing, deploying the demo or changing repository visibility.
