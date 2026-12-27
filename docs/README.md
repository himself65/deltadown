# The website

First page, documentation and playground, in English and Chinese. Built with [Fumadocs](https://fumadocs.dev) as a static export.

```sh
npm ci
npm run dev        # http://localhost:3000
npm run build      # writes out/
npm run start      # serves out/
```

| To change | Look at |
| --- | --- |
| A page | `content/docs/<name>.mdx` and `<name>.zh.mdx`. The order is in `meta.json` and `meta.zh.json` |
| The first page | `app/[lang]/(home)/page.tsx` |
| Colors and type | `app/global.css` |
| The answers in the demos | `samples/` |

Pages are for developers and coding agents: code to copy first, then rules. Measurements belong on the benchmark page only.

## Check it

```sh
npm run types
npm run examples   # runs the samples and compares their output with the page
npm run build && npm run links
```

A sample with `twoslash` is also type-checked by the build. `norun` keeps it from being run.

## After a change to the packages

The site installs the two archives in `vendor/`. Build the packages, pack them into `docs/vendor`, and install them again:

```sh
# in the root of the repository
npm pack --pack-destination docs/vendor
(cd packages/react && npm pack --pack-destination ../../docs/vendor)
cd docs && npm install ./vendor/deltadown-0.0.0.tgz ./vendor/deltadown-react-0.0.0.tgz
```

## After a new measurement

`npm run data` reads `../bench/website/results` and writes `data/`. Every number on the site comes from there.

## With the first release on npm

Set `released` in `lib/shared.ts` to `true`. The quick start then shows `npm install`.

A site below the root of its domain needs `NEXT_PUBLIC_BASE_PATH`, for example `/deltadown`.
