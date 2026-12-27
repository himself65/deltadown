<script lang="ts">
import type { TagProps } from '../src/index.js';

const { text, attributes }: TagProps = $props();
</script>

<cite title={attributes.url}>{text}</cite>
