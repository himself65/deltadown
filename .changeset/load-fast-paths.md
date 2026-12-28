---
"deltadown": minor
"@deltadown/react": patch
"@deltadown/dom": patch
"@deltadown/vue": patch
"@deltadown/svelte": patch
"@deltadown/solid": patch
"@deltadown/angular": patch
---

A page in a browser first loads a smaller parser: 38.6 kB instead of 49.0 kB for `@deltadown/react`, with Marked and gzip. The first stream loads the fast paths, 13 kB, in the background, and streams change to them between two writes. The tokens are the same before and after. Until then a long list or table is read again with every write. Import `deltadown/eager` to have everything from the start, as Node.js and React Native do.
