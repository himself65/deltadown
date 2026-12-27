---
"marked-incremental": patch
---

Keep completed inline spans when a write finishes a paragraph and starts another block. Avoid redundant boundary scans and table probes, and skip unnecessary parsing of plain inline suffixes.
