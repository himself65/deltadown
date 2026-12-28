---
'deltadown': minor
---

With `cjkUrlBoundary`, link an address that starts with `www.` directly after a CJK character or full-width punctuation, as in `见www.example.com（官网）`. Marked wants a space before it, which Chinese and Japanese text does not have. A later address with `@` also no longer turns a part of `awww.example.com` into a link. Without the option nothing changes.
