---
"marked-incremental": patch
---

Avoid a third block pass after failed speculation. Each write now sends at most twice the normalized prefix length to the block lexer. Nested inline processing and runtime costs remain input-dependent.
