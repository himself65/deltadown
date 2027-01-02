---
'deltadown': patch
---

Write formulas and references to footnotes in the alternative text of an image as text, as the views do: a formula without its marks, and nothing for a reference. Before, `alt` had their HTML in it. A renderer of your own gets the same when it asks for text with `this.parser.textRenderer`, so the `id` that it makes for a heading with a formula can change.
