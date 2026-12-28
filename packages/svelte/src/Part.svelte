<script lang="ts">
import type { ElementView, Props, View } from 'deltadown/view';
import type { Component, Snippet } from 'svelte';
import { own } from './own.js';
import type { Looks } from './types.js';
import Views from './Views.svelte';

const { view, tags, components, part }: Looks & { view: View } = $props();

type Any = Component<object & { children?: Snippet }>;

const Own = $derived(part?.(view));

/** What the application gives for this part: a component, or the name of another element. */
const Found = $derived.by(() => {
  if (view.kind === 'text') return undefined;
  if (view.kind === 'tag') return own(tags, view.props.name) as Any | undefined;
  const name = view.kind === 'element' ? view.name : view.kind === 'code' ? 'codeBlock' : 'math';
  return own(components, name) as Any | string | undefined;
});

/** These elements cannot contain anything. */
const empty = /^(?:area|base|br|col|embed|hr|img|input|link|meta|param|source|track|wbr)$/;

/** In the browser, Svelte sets `checked` only as a property. This is the attribute. */
const attributes = ({ checked, ...props }: Props) =>
  checked ? { ...props, defaultChecked: true } : props;
</script>

{#if Own}
  <Own part={view} {draw} />
{:else if Own === null}
  <!-- Nothing. -->
{:else if view.kind === 'text'}
  {view.text}
{:else if typeof Found === 'function'}
  {#if view.kind === 'element' && !empty.test(view.name)}
    <Found {...view.props}>
      <Views views={view.children} {tags} {components} {part} />
    </Found>
  {:else}
    <Found {...view.props} />
  {/if}
{:else if view.kind === 'element'}
  {@render element(Found ?? view.name, view)}
{:else}
  <Views views={view.children} {tags} {components} {part} />
{/if}

{#snippet draw(parts: readonly View[])}
  <Views views={parts} {tags} {components} {part} />
{/snippet}

{#snippet element(name: string, { props, children }: ElementView)}
  {#if name === 'input'}
    <input {...attributes(props)}>
  {:else if empty.test(name)}
    <svelte:element this={name} {...props} />
  {:else}
    <svelte:element this={name} {...props}>
      <Views views={children} {tags} {components} {part} />
    </svelte:element>
  {/if}
{/snippet}
