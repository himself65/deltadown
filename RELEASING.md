# Releases

Use [Changesets](https://github.com/changesets/changesets) for reviewed versions and changelogs. A merged version PR starts a release, and nothing reaches npm before a maintainer approves it.

## Prepare and review

1. Run `pnpm run changeset` for user-visible library changes. Describe the effect and any migration. Use a patch for a compatible fix or optimization, a minor for a compatible feature, a major for a breaking public contract. Document every Marked compatibility change.
2. On a release branch run `pnpm run changeset status` then `pnpm run version:packages`. Review `CHANGELOG.md`, the version, the lockfile and the consumed changesets in a PR. Use [prerelease mode](https://github.com/changesets/changesets/blob/main/docs/prereleases.md) for candidates.
3. Run `pnpm run check` and `pnpm run test:package ./artifacts` in the root, and `pnpm run test:extended` and `pnpm run test:proofs` in `packages/deltadown`. `test:package` packs all eight packages, checks their files and tests ESM imports and TypeScript declarations outside the checkout. Use an empty output directory for a repeated version.
4. Review the final commit and merge the PR. This starts the workflow below. It publishes every version that npm does not have yet, so a merge without a new version publishes nothing.
5. Approve the job `publish` on GitHub. The summary of the run lists the packages. **This is the last gate:** the versions are public right after it, and a version cannot be replaced. Stable releases use `latest` and prereleases use `next`.

The workflow needs no tag. To mark a release, an admin can tag the published commit afterwards: `v<version>` for `deltadown`, or `@deltadown/react@<version>` when only packages for frameworks changed.

## Trusted publishing

GitHub Actions publishes to npm with [trusted publishing](https://docs.npmjs.com/trusted-publishers/), so there is no npm token to store. npm asks for no 2FA: whoever can approve the job on GitHub can publish. Protect that account accordingly.

- **npm:** each of the eight packages trusts the repository `himself65/deltadown`, the workflow `release.yml` and the environment `npm`, with permission to publish. npm needs a package to exist before it accepts this, so version 0.0.1 is a placeholder without code. For a new package do the same: publish a placeholder, then run `npm trust github <package> --file release.yml --repo himself65/deltadown --env npm --allow-publish`. npm removes a new connection without a successful publish within two days.
- **GitHub:** the environment `npm` accepts only the branch `main`, and a maintainer approves each job. Only admins can create, move or delete the tags `v*` and `@deltadown/*`.

## The workflow

[release.yml](.github/workflows/release.yml) starts when a `package.json` in `packages` changes on `main`. It looks up which versions npm does not have, reruns CI, checks the archives and transfers only them to a separate job with OIDC, which publishes them in order after the approval. If it stops halfway, start it again with the button "Run workflow" on `main`: it continues with what is missing. For a bad published build, ship a corrected version and deprecate the affected one.

## A new version of Marked

`src/versions.ts` in `packages/deltadown` lists the versions of Marked with fast paths. The workflow `marked.yml` tests the newest Marked 18 every day and fails in two cases:

- The version has unknown rules. It works, but gives the complete text to Marked with every write. Raise `marked` in the repository, run all checks of a grammar change from [AGENTS.md](AGENTS.md), adapt the fast paths, then add the fingerprint that `pnpm run test:versions` prints.
- The version has known rules, but changed code gives other tokens. Users get wrong results with it. Exclude the version in the peer dependency until the fast paths follow it.

## The framework packages

All packages are pnpm workspaces with versions of their own. `pnpm run version:packages` also raises `@deltadown/react`, `react-native`, `dom`, `vue`, `svelte`, `solid` and `angular` when `deltadown` gets a new version, because their peer dependency names one exact version. A package comes after those it needs: `deltadown`, `dom`, then the others. `scripts/unpublished.mjs` has the order.

## Native consumers after 1.0

Once a stable 1.0 release is available, validate the released archive in the target JavaScript engines before switching a streaming reader. Keep the reader's configured grammar as the reference. The standalone lexer targets stock Marked, and the hook delegates custom tokenizers to Marked. A successful render through that fallback does not demonstrate incremental parsing.

Replay the same message boundaries through the existing reader and the candidate. Check complete token values including links, immutable snapshots, unchanged row identities, and final text, layout and selection. Measure p95 update latency and memory against the reader's current incremental path. Separate lexer time from conversion, bridge transfer and native layout. Leave the reader on its current implementation if grammar or end-to-end performance regresses.

## The website

[deltadown.dev](https://deltadown.dev) is the project `deltadown` on Vercel. It is connected to GitHub: a merge to `main` deploys it, and every pull request gets a preview. `apps/website/vercel.json` has the commands for the installation and the build.
