<script lang="ts">
import type { CodeBlockProps } from '../src/index.js';
import { runs } from './runs.js';

const { code, language, meta, done }: CodeBlockProps = $props();

$effect(() => {
  runs.push(['code', code, language, meta, done]);
});
</script>

<code-view>{code}</code-view>
