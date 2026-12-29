# @deltadown/react-native

## 1.3.0

### Minor Changes

- 32e696d: A `text` component gets `lines` for a text that `joinText` made: the line breaks, the indent with the marker, and the words of each line. A native text view can use them to start the wrapped lines of an item beside its marker, or to leave characters out of a copy.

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

- 3c12d43: Add components for links (`a`), tables (`table`) and all text (`text`), and `part` to draw any part of the answer your way. `joinText` puts paragraphs, headings and lists that follow each other in one text, so that a selection can go across them. `part` returns `undefined` for what is drawn as usual.

## 1.0.0

### Major Changes

- First public release. From here on, a breaking change to the public API needs a new major version.

### Patch Changes

- b007b59: First version of the package for React Native. It draws headings, lists, tasks, tables, quotes, code, notes and your own tags with native components, in the light and dark colors of the system. It reads the text with the same code as the packages for the web.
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
