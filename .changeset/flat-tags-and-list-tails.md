---
"deltadown": patch
---

Skip masking for declared tags surrounded by plain text. Continue a partly written bold list label without repeating block parsing, including when a chunk ends with spaces.

Reuse the unchanged text and code spans before a final closed tag when a snapshot changes only its literal body. Refresh that tag in HTML even after skipped renders.
