# Releases

Use [Changesets](https://github.com/changesets/changesets) for reviewed versions and changelogs. The repository is private, the manifest has `private: true` and the first minor changeset is pending. `0.0.0` is a local development version. No push, tag or merged PR uploads to npm.

## Prepare and review

1. Run `npm run changeset` for user-visible library changes. Describe the effect and any migration. Use a patch for a compatible fix or optimization, a minor for a compatible feature, a major for a breaking public contract. Document every Marked compatibility change.
2. On a release branch run `npm run changeset -- status` then `npm run version:packages`. Review `CHANGELOG.md`, the version, the lockfile and the consumed changesets in a PR. Use [prerelease mode](https://github.com/changesets/changesets/blob/main/docs/prereleases.md) for candidates.
3. Run `npm run check` and `npm run test:package -- ./artifacts` in the root, and `npm run test:extended` and `npm run test:proofs` in `packages/deltadown`. This last command packs the real archive, checks an exact file allowlist and tests ESM imports and TypeScript declarations outside the checkout. Use an empty output directory for a repeated version.
4. Review the archive and the final commit. Only cut a `v<version>` tag after release approval. Push the reviewed tag, then select this exact tag for the manual workflow. Stable releases use `latest` and prereleases use `next`.

## First public release

Keep the privacy guards until the owner explicitly chooses to open the repository and release the package. Verify the npm name and owner, update the installation instructions and remove `private: true` in the reviewed release PR. No npm name has been reserved.

If the package does not yet exist, a maintainer must bootstrap it using an authorized npm account with 2FA. After approval to go public, use `npm stage publish ./artifacts/<checked-file>.tgz --access public --tag next` for a preview, or `latest` for a stable version. **Staging a new name creates a public placeholder immediately.** Never use this command for a private rehearsal. Inspect and approve the staged artifact on npm.

## Subsequent versions

Configure [npm trusted publishing](https://docs.npmjs.com/trusted-publishers/) for `himself65/deltadown`, filename `release.yml`, GitHub environment `npm`. Grant staging only. Keep direct publishing and dist-tag changes disabled. Configure required reviewers and protected release tags on GitHub, then set the repository variable `NPM_STAGING_ENABLED=true`.

The [manual workflow](.github/workflows/release.yml) verifies the selected version tag, reruns CI, checks the tarball and transfers only that artifact to a separate job with OIDC. It requests [npm staging](https://docs.npmjs.com/staged-publishing/). No stored npm token is needed. Review the version, SHA, dist-tag and contents in npm before approving with 2FA. Reject a bad stage. For a bad published build, ship a corrected version and deprecate the affected one.

## The framework packages

All packages are npm workspaces with versions of their own. `npm run version:packages` also raises `@deltadown/react`, `dom`, `vue`, `svelte`, `solid` and `angular` when `deltadown` gets a new version, because their peer dependency names one exact version. The release workflow publishes `deltadown` only: pack the others by hand after the core, and `dom` before `angular`, which depends on it. The `@deltadown` scope on npm has not been reserved.

## Native consumers after 1.0

Once a stable 1.0 release is available, validate the released archive in the target JavaScript engines before switching a streaming reader. Keep the reader's configured grammar as the reference. The standalone lexer targets stock Marked, and the hook delegates custom tokenizers to Marked. A successful render through that fallback does not demonstrate incremental parsing.

Replay the same message boundaries through the existing reader and the candidate. Check complete token values including links, immutable snapshots, unchanged row identities, and final text, layout and selection. Measure p95 update latency and memory against the reader's current incremental path. Separate lexer time from conversion, bridge transfer and native layout. Leave the reader on its current implementation if grammar or end-to-end performance regresses.
