import type { MarkdownOptions } from 'deltadown';
import type { CodeBlockProps, MathProps, TagProps, ViewSettings } from 'deltadown/view';
import type { Component } from 'svelte';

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

/** What the application gives to draw with. */
export interface Looks {
  tags: Tags;
  components: Components;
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
  /** Your elements in place of the plain ones. Pictures are text until there is an `img`. */
  components?: Components | undefined;
  /** Draws HTML: pass `html`. Without it, HTML is text. */
  html?: ViewSettings['html'];
  /** The start of the ids of footnotes. By default it is different for every component. */
  id?: string | undefined;
}
