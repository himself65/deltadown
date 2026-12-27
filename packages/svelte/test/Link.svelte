<script lang="ts">
import type { Snippet } from 'svelte';

const { href, title, children }: { href: string; title?: string; children: Snippet } = $props();
</script>

<a {href} {title} target="_blank">{@render children()}</a>
