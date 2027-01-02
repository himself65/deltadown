---
'deltadown': patch
---

Keep the text and the tokens together when `update` throws a `RangeError`. After such an error the stream could still have the old text. Then an `update('')` showed it again, and a `write` continued it.
