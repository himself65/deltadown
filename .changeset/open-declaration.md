---
'deltadown': patch
---

Show `<!` in ordinary text while it is streamed. Before, it hid the rest of its paragraph until the next block. It now waits only while a comment, a declaration or CDATA can still follow.
