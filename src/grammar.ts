import type { MarkedExtension } from 'marked';
import { type TagRules, tagExtension } from './tags.js';

export interface MarkdownOptions {
  /** Opt in to a literal inline tag by listing the attributes to expose. */
  tags?: TagRules;
}

/** A stateless Marked extension for one-shot parsing with the same grammar. */
export function createMarkdownExtension(options: MarkdownOptions): MarkedExtension {
  const extension: MarkedExtension = {};
  if (options.tags) extension.extensions = [tagExtension(options.tags)];
  return extension;
}
