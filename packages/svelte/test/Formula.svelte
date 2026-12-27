<script lang="ts">
import type { MathProps } from '../src/index.js';

const { text, display, done }: MathProps = $props();
</script>

<var data-display={String(display)} data-done={String(done)}>{text}</var>
