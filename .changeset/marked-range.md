---
"deltadown": minor
"@deltadown/react": patch
"@deltadown/dom": patch
"@deltadown/vue": patch
"@deltadown/svelte": patch
"@deltadown/solid": patch
"@deltadown/angular": patch
---

Accept every Marked 18. Versions that the fast paths have been checked with, now 18.4.3 and 18.4.4, stay incremental. With any other version each write gives the complete text to Marked, so the tokens and the HTML are always those of the installed version. The new property `incremental` of a stream says which of the two applies.
