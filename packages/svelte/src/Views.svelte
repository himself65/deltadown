<script lang="ts">
import type { View } from 'deltadown/view';
import Part from './Part.svelte';
import type { Looks } from './types.js';

const { views, tags, components }: Looks & { views: readonly View[] } = $props();
</script>

<!-- By place, not by key: text is added at the end, and what is there changes in its place. -->
{#each views as view}
  {#if view.kind === 'text'}
    {view.text}
  {:else}
    <Part {view} {tags} {components} />
  {/if}
{/each}
