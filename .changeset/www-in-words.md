---
'deltadown': patch
---

With `cjkUrlBoundary` and Marked 18.0.0 to 18.1.2, read a `www.` within a word like Marked. Before, text such as `awww.example.com` or `"www.example.com"` threw `RangeError: Maximum call stack size exceeded`.
