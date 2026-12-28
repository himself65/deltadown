# @deltadown/react

## 1.2.0

### Minor Changes

- 3ba59fc: Add `pendingTags`, off by default. With it, the component for one of your tags is drawn as soon as the name of the tag is complete, with `pending: true` and the attributes that have arrived. It stays mounted when the opening tag is complete. Use it to show a placeholder while a long address arrives.

### Patch Changes

- Updated dependencies [d670a90]
- Updated dependencies [d60bdd6]
- Updated dependencies [d9d1a3b]
- Updated dependencies [3ba59fc]
- Updated dependencies [5aebde0]
- Updated dependencies [100c7fb]
- Updated dependencies [d60bdd6]
- Updated dependencies [ffc296b]
  - deltadown@1.1.0

## 1.1.0

### Minor Changes

- 3c12d43: Add `token` to `Markdown`: a function that draws any token at any depth, also those that you add to the `tokens` yourself. What it returns `undefined` for is drawn as usual.

## 1.0.0

### Major Changes

- First public release. From here on, a breaking change to the public API needs a new major version.

### Patch Changes

- `StyledMarkdown` also asks before a link such as `//example.com` or `\\example.com` opens. Browsers read these as links to another site. A `confirmLinks` function gets the address with the protocol of the page, so `new URL(url)` works.
- c8e3707: First version of the packages for vanilla JavaScript, Vue, Svelte, Solid and Angular. They draw the same elements as `@deltadown/react`, which now shares its reading of the text with them.
- A page in a browser first loads a smaller parser: 38.6 kB instead of 49.0 kB for `@deltadown/react`, with Marked and gzip. The first stream loads the fast paths, 13 kB, in the background, and streams change to them between two writes. The tokens are the same before and after. Until then a long list or table is read again with every write. Import `deltadown/eager` to have everything from the start, as Node.js and React Native do.
- ea98ba0: Follow Marked 18.4.4. An open code block keeps the blank lines at its end, the text of a paragraph has no indentation, and neither a label nor a title of a definition crosses a blank line.
- 87242ab: Accept every Marked 18. Versions that the fast paths have been checked with, now 18.4.3 and 18.4.4, stay incremental. With any other version each write gives the complete text to Marked, so the tokens and the HTML are always those of the installed version. The new property `incremental` of a stream says which of the two applies.
- Updated dependencies [b0e5e4b]
- Updated dependencies [39f6023]
- Updated dependencies [ea49487]
- Updated dependencies [f0a4683]
- Updated dependencies [af70a90]
- Updated dependencies [257866e]
- Updated dependencies [4e0367d]
- Updated dependencies [1f2aecf]
- Updated dependencies [57d3ff3]
- Updated dependencies [7a444a7]
- Updated dependencies
- Updated dependencies [4e0367d]
- Updated dependencies [14b9812]
- Updated dependencies [4f7dbc2]
- Updated dependencies [3b99829]
- Updated dependencies [f35bd83]
- Updated dependencies [a5f082c]
- Updated dependencies [0d6a012]
- Updated dependencies [4d4b4a2]
- Updated dependencies [4e0367d]
- Updated dependencies [6f08279]
- Updated dependencies [ecb42e5]
- Updated dependencies [53d2c6d]
- Updated dependencies
- Updated dependencies [3620698]
- Updated dependencies [ea98ba0]
- Updated dependencies [87242ab]
- Updated dependencies [3cc15a7]
- Updated dependencies [178623b]
- Updated dependencies [17062a1]
- Updated dependencies [b57b687]
- Updated dependencies [7c8b9b3]
- Updated dependencies [c6a173d]
- Updated dependencies [05ff334]
- Updated dependencies [04b7821]
- Updated dependencies [0aaa737]
- Updated dependencies [bc6a634]
- Updated dependencies [cc00ec4]
- Updated dependencies [0fe39e6]
- Updated dependencies [68ea863]
- Updated dependencies [f685496]
- Updated dependencies [e3ec4dd]
- Updated dependencies [4e0367d]
- Updated dependencies [d4f300e]
- Updated dependencies [46f7ac0]
- Updated dependencies [df41cf2]
- Updated dependencies [26235b4]
- Updated dependencies [e45cc20]
- Updated dependencies [3245c0d]
- Updated dependencies [f0331fb]
  - deltadown@1.0.0
