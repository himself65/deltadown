<script lang="ts">
import type { PartProps } from '../src/index.js';
import { runs } from './runs.js';

const { part, draw }: PartProps = $props();
runs.push(['box']);
</script>

<aside>{@render draw(part.kind === 'text' ? [] : part.children)}</aside>
