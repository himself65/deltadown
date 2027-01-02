---
'deltadown': patch
---

Keep a formula or a footnote mark that is in the address, the title or the label of a link definition. With `math` or `footnotes`, it turned into characters that only the library uses, in `tokens.links` and in every link to the definition, so these links were broken. Backslashes in such an address or title now go away as in Marked: `[a](https://en.wikipedia.org/wiki/Foo_\(bar\))` leads to `Foo_(bar)`. Table rows with formulas also keep their objects while the table grows.
