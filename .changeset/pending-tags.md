---
'deltadown': minor
'@deltadown/react': minor
'@deltadown/react-native': minor
'@deltadown/dom': minor
'@deltadown/vue': minor
'@deltadown/svelte': minor
'@deltadown/solid': minor
'@deltadown/angular': minor
---

Add `pendingTags`, off by default. With it, the component for one of your tags is drawn as soon as the name of the tag is complete, with `pending: true` and the attributes that have arrived. It stays mounted when the opening tag is complete. Use it to show a placeholder while a long address arrives.
