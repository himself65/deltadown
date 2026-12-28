import type { MarkdownOptions } from 'deltadown';
import type { CodeBlockProps, MathProps, TagProps, View, ViewSettings } from 'deltadown/view';
import type { Component, Snippet } from 'svelte';

export interface Components {
  /** A whole block of code, in place of `pre` and `code`. */
  codeBlock?: Component<CodeBlockProps> | undefined;
  /** A formula. Needs `options.math`. */
  math?: Component<MathProps> | undefined;
  /**
   * Another element in place of a plain one, by its name. A component gets the attributes by their
   * names in HTML, and what the element contains as the snippet `children`.
   */
  [name: string]: string | Component<never> | undefined;
}

export type Tags = Record<string, Component<TagProps>>;

/** A part of the text: a word, an element, a tag, a formula or a block of code. */
export type Part = View;

/** What a component from `part` gets. */
export interface PartProps {
  part: Part;
  /** Draws parts as usual, such as `part.children`. */
  draw: Snippet<[parts: readonly Part[]]>;
}

/**
 * Finds the component for any part, at any depth. For `undefined` the part is drawn as usual, and
 * for `null` not at all.
 */
export type DrawPart = (part: Part) => Component<PartProps> | null | undefined;

/** What the application gives to draw with. */
export interface Looks {
  tags: Tags;
  components: Components;
  part: DrawPart | undefined;
}

export interface MarkdownProps {
  /** The complete text so far. */
  text: string;
  /**
   * More text can arrive: marks at the end that can still become something else wait, and what is
   * open is closed. True by default. Pass `false` with the last text.
   */
  streaming?: boolean | undefined;
  /** The grammar, as for `createIncrementalLexer`. A name in `tags` needs no rule of its own. */
  options?: MarkdownOptions | undefined;
  /** Components for your own tags, by name. */
  tags?: Tags | undefined;
  /**
   * Draws the component of a tag from the end of its name on, with `pending` and the attributes
   * that are complete. Without it, nothing is drawn until the opening tag is complete.
   */
  pendingTags?: boolean | undefined;
  /** Your elements in place of the plain ones. Pictures are text until there is an `img`. */
  components?: Components | undefined;
  /** Draws any part your way. It comes before `tags` and `components`. */
  part?: DrawPart | undefined;
  /** Draws HTML: pass `html`. Without it, HTML is text. */
  html?: ViewSettings['html'];
  /** The start of the ids of footnotes. By default it is different for every component. */
  id?: string | undefined;
}
