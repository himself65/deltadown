---
"marked-incremental": patch
---

Keep the full message when lexing throws. A subsequent write, even an empty one, retries the accepted source. Reduce retained memory for long lists, links, tables and code fences. Avoid repeated full parsing after a code block with bracketed type annotations or slices.
