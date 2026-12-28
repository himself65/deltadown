# Releases

Use [Changesets](https://github.com/changesets/changesets) for reviewed versions and changelogs. The repository is private and npm only has placeholders. The first release is 1.0.0 for all eight packages. No push, tag or merged PR uploads to npm.

## Prepare and review

1. Run `pnpm run changeset` for user-visible library changes. Describe the effect and any migration. Use a patch for a compatible fix or optimization, a minor for a compatible feature, a major for a breaking public contract. Document every Marked compatibility change.
2. On a release branch run `pnpm run changeset status` then `pnpm run version:packages`. Review `CHANGELOG.md`, the version, the lockfile and the consumed changesets in a PR. Use [prerelease mode](https://github.com/changesets/changesets/blob/main/docs/prereleases.md) for candidates.
3. Run `pnpm run check` and `pnpm run test:package ./artifacts` in the root, and `pnpm run test:extended` and `pnpm run test:proofs` in `packages/deltadown`. `test:package` packs all eight packages, checks their files and tests ESM imports and TypeScript declarations outside the checkout. Use an empty output directory for a repeated version.
4. Review the archive and the final commit. Only cut a tag after release approval: `v<version>` for a new version of `deltadown`, or `@deltadown/react@<version>` when only packages for frameworks changed. One tag releases every version that npm does not have yet. Push the reviewed tag, then select this exact tag for the manual workflow and type it again. Stable releases use `latest` and prereleases use `next`.

## Trusted publishing

GitHub Actions uploads to npm with [trusted publishing](https://docs.npmjs.com/trusted-publishers/), so there is no npm token to store. It may only [stage](https://docs.npmjs.com/staged-publishing/) a version: a maintainer approves each one on npm with 2FA. The first release takes the same way.

- **npm:** each of the eight packages trusts the repository `himself65/deltadown`, the workflow `release.yml` and the environment `npm`, for staging only. npm needs a package to exist before it accepts this, so version 0.0.1 is a placeholder without code. For a new package do the same: publish a placeholder, then run `npm trust github <package> --file release.yml --repo himself65/deltadown --env npm --allow-stage-publish`.
- **GitHub:** the environment `npm` accepts only the tags `v*` and `@deltadown/*`, and only admins can create, move or delete these tags. The workflow does not run while the repository is private or the variable `NPM_STAGING_ENABLED` is not `true`.

## First public release

1. Make the repository public. The archives and the website link to it. Then add a required reviewer to the environment `npm`, which GitHub does not offer for this repository while it is private.
2. Set the variable `NPM_STAGING_ENABLED` to `true`.
3. Merge the version PR, tag it as `v1.0.0`, push the tag and run the workflow for it.
4. Inspect and approve the eight packages on npm in the order of the workflow.
5. Set `released` in `apps/website/lib/shared.ts` to `true` and merge that, which deploys the website. The quick start then shows `npm install`.

## The workflow

The [manual workflow](.github/workflows/release.yml) verifies the selected version tag, reruns CI, checks the archives and transfers only them to a separate job with OIDC, which stages them in order. If it stops halfway, approve or reject what is staged before the next run. Review the version, SHA, dist-tag and contents in npm before approving with 2FA. Reject a bad stage. For a bad published build, ship a corrected version and deprecate the affected one.

## A new version of Marked

`src/versions.ts` in `packages/deltadown` lists the versions of Marked with fast paths. The workflow `marked.yml` tests the newest Marked 18 every day and fails in two cases:

- The version has unknown rules. It works, but gives the complete text to Marked with every write. Raise `marked` in the repository, run all checks of a grammar change from [AGENTS.md](AGENTS.md), adapt the fast paths, then add the fingerprint that `pnpm run test:versions` prints.
- The version has known rules, but changed code gives other tokens. Users get wrong results with it. Exclude the version in the peer dependency until the fast paths follow it.

## The framework packages

All packages are pnpm workspaces with versions of their own. `pnpm run version:packages` also raises `@deltadown/react`, `react-native`, `dom`, `vue`, `svelte`, `solid` and `angular` when `deltadown` gets a new version, because their peer dependency names one exact version. A package comes after those it needs: `deltadown`, `dom`, then the others. `scripts/pack.mjs` has the order.

## Native consumers after 1.0

Once a stable 1.0 release is available, validate the released archive in the target JavaScript engines before switching a streaming reader. Keep the reader's configured grammar as the reference. The standalone lexer targets stock Marked, and the hook delegates custom tokenizers to Marked. A successful render through that fallback does not demonstrate incremental parsing.

Replay the same message boundaries through the existing reader and the candidate. Check complete token values including links, immutable snapshots, unchanged row identities, and final text, layout and selection. Measure p95 update latency and memory against the reader's current incremental path. Separate lexer time from conversion, bridge transfer and native layout. Leave the reader on its current implementation if grammar or end-to-end performance regresses.

## The website

[deltadown.dev](https://deltadown.dev) is the project `deltadown` on Vercel. It is connected to GitHub: a merge to `main` deploys it, and every pull request gets a preview. `apps/website/vercel.json` has the commands for the installation and the build.
