import type { MarkedExtension, TokenizerObject } from 'marked';
import markedCjkFriendly from 'marked-cjk-friendly';
import { type TagRules, tagExtension } from './tags.js';

export interface MarkdownOptions {
  /** Opt in to a literal inline tag by listing the attributes to expose. */
  tags?: TagRules;
  /** Use marked-cjk-friendly to recognize emphasis adjacent to CJK text. */
  cjkEmphasis?: boolean;
  /** Set to false to require a double tilde for strikethrough. */
  singleTilde?: boolean;
  /** End bare URLs at full-width punctuation. */
  cjkUrlBoundary?: boolean;
}

const punctuation = /[。．，、？！：；（）【】「」『』〈〉《》“”‘’［］～…—]/;

// Only the stock bare-URL rule is affected. Explicit link destinations
// and angle autolinks keep punctuation that belongs to their URL.
const url: TokenizerObject['url'] = function (src) {
  const text = this.rules.inline.url.exec(src)?.[0];
  if (!text) return false;
  const end = text.search(punctuation);
  if (end < 1 || /[\s<]/.test(text.slice(0, end))) return false;
  return this.url(text.slice(0, end));
};

/** A stateless Marked extension for one-shot parsing with the same grammar. */
export function createMarkdownExtension(options: MarkdownOptions): MarkedExtension {
  const extension: MarkedExtension = {};
  const { cjkEmphasis, singleTilde, cjkUrlBoundary } = options;
  const tokenizer: TokenizerObject = cjkEmphasis ? { ...markedCjkFriendly().tokenizer } : {};
  if (singleTilde === false) {
    const underlying = tokenizer.del;
    tokenizer.del = function (src, masked, before) {
      if (src[0] === '~' && src[1] !== '~') return;
      return underlying ? underlying.call(this, src, masked, before) : false;
    };
  }
  if (cjkUrlBoundary) tokenizer.url = url;
  if (Object.keys(tokenizer).length) extension.tokenizer = tokenizer;
  if (options.tags) extension.extensions = [tagExtension(options.tags)];
  return extension;
}
