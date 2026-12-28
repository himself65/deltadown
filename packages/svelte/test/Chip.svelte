<script lang="ts">
import type { PartProps } from '../src/index.js';

const { part }: PartProps = $props();
</script>

<mark>{part.kind === 'text' ? part.text.slice(1) : ''}</mark>
