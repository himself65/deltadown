<script lang="ts">
  import { createIncrementalLexer } from 'deltadown';
  import DOMPurify from 'dompurify';
  import { Marked, type Token } from 'marked';

  const stream = createIncrementalLexer();
  const marked = new Marked();
  let tokens = $state.raw<Token[]>([]);
  const html = (token: Token) => DOMPurify.sanitize(marked.parser([token]));

  export function write(chunk: string) {
    tokens = stream.write(chunk);
  }
</script>

{#each tokens as token, i (i)}
  <div>{@html html(token)}</div>
{/each}
