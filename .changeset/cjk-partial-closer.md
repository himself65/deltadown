---
"deltadown": patch
---

Avoid reparsing an open CJK paragraph when emphasis arrives one star at a time. Keep trailing stars provisional until the next write without changing the default emphasis grammar.

Parse plain paragraphs with declared tags directly and reuse verified tag boundaries across consecutive body edits. Avoid reparsing a list when updating a single bold label or finishing a paragraph after a tight list.
