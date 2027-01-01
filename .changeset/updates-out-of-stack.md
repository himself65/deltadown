---
'deltadown': patch
---

Forget the old text when `update` throws a `RangeError`. An `update('')` after such an error showed the old text again.
