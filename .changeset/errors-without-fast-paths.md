---
'deltadown': patch
---

Read the complete text again after an error with a version of Marked that has no fast paths. When a call threw a `RangeError`, the next one could return the tokens of an older text or none.
