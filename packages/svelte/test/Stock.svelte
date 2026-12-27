<script lang="ts">
import type { TagProps } from '../src/index.js';

const { text, done }: TagProps = $props();
</script>

<b data-done={String(done)}>{text}</b>
