<script lang="ts">
import type { Snippet } from 'svelte';
import { runs } from './runs.js';

const { children, ...rest }: { children: Snippet } = $props();

const attributes = () => {
  runs.push(['paragraph']);
  return { ...rest };
};
</script>

<div {...attributes()}>{@render children()}</div>
