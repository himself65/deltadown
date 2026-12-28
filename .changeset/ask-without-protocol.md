---
"@deltadown/react": patch
---

`StyledMarkdown` also asks before a link such as `//example.com` or `\\example.com` opens. Browsers read these as links to another site. A `confirmLinks` function gets the address with the protocol of the page, so `new URL(url)` works.
