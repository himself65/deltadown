<script lang="ts">
  import { Markdown } from '@deltadown/svelte';
  import '@deltadown/svelte/styles.css';

  let { text, streaming }: { text: string; streaming: boolean } = $props();
</script>

<div class="deltadown">
  <Markdown {text} {streaming} />
</div>
