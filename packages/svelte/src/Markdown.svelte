<!-- @component Draws Markdown that is still arriving. What did not change is not drawn again. -->
<script lang="ts">
import type { MarkdownOptions } from 'deltadown';
import { createView } from 'deltadown/view';
import { stable } from './own.js';
import type { Components, MarkdownProps, Tags } from './types.js';
import Views from './Views.svelte';

const uid = $props.id();
const {
  text,
  streaming = true,
  options,
  tags,
  pendingTags = false,
  components,
  part,
  html,
  id = `${uid}-`,
}: MarkdownProps = $props();

// People write these objects in place, so they are compared by value.
const ownTags = $derived.by(stable((): Tags => tags ?? {}));
const ownComponents = $derived.by(stable((): Components => components ?? {}));
const draw = $derived(html);
const key = $derived(
  JSON.stringify([options ?? {}, Object.keys(ownTags), pendingTags, !!ownComponents.img, id]),
);

const stream = $derived.by(() => {
  const [options, tags, pendingTags, images, id] = JSON.parse(key) as [
    MarkdownOptions,
    string[],
    boolean,
    boolean,
    string,
  ];
  return createView({ options, tags, pendingTags, images, html: draw, id });
});
// Not `$state`: a proxy would hide that a part is the same object as before.
const views = $derived(stream.update(text, streaming));
</script>

<Views {views} tags={ownTags} components={ownComponents} {part} />
