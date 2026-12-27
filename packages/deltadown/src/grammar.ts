import { Lexer, type MarkedExtension, type TokenizerObject } from 'marked';
import markedCjkFriendly from 'marked-cjk-friendly';
import { inlineReader, tagContext } from './tag-inline.js';
import { tagTable } from './tag-table.js';
import { TagGrammar, type TagRules, tagExtension } from './tags.js';

export interface MarkdownOptions {
  /** Opt in to a literal inline tag by listing the attributes to expose. */
  tags?: TagRules;
  /** Use marked-cjk-friendly to recognize emphasis adjacent to CJK text. */
  cjkEmphasis?: boolean;
  /** Set to false to require a double tilde for strikethrough. */
  singleTilde?: boolean;
  /** End bare URLs at full-width punctuation. */
  cjkUrlBoundary?: boolean;
  /**
   * Formulas: `$$…$$`, `\\(…\\)` and `\\[…\\]`. `$…$` is a formula with `singleDollar` only, because
   * a dollar sign is often a price.
   */
  math?: boolean | { singleDollar?: boolean };
  /** Footnotes: `[^1]` in the text and `[^1]: The note.` */
  footnotes?: boolean;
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

export interface Grammar {
  extension: MarkedExtension;
  tags?: TagGrammar;
  cjk?: boolean;
}

export function compileGrammar(options: MarkdownOptions): Grammar {
  const extension: MarkedExtension = {};
  const { cjkEmphasis, singleTilde, cjkUrlBoundary } = options;
  const grammar: Grammar = { extension, cjk: !!cjkEmphasis };
  const tokenizer: TokenizerObject = cjkEmphasis ? { ...markedCjkFriendly().tokenizer } : {};
  if (singleTilde === false) {
    const underlying = tokenizer.del;
    tokenizer.del = function (src, masked, before) {
      if (src.startsWith('~') && src[1] !== '~') return;
      return underlying ? underlying.call(this, src, masked, before) : false;
    };
  }
  if (cjkUrlBoundary) tokenizer.url = url;
  if (options.tags) {
    const tags = new TagGrammar(options.tags);
    if (tags.names.size) {
      grammar.tags = tags;
      extension.extensions = [tagContext(tags), tagExtension(tags)];
      extension.hooks = {
        provideLexer(block) {
          // eslint-disable-next-line @typescript-eslint/unbound-method -- A static method that does not use `this`.
          if (block) return Lexer.lex;
          return (src, options) => inlineReader(tags, src, options);
        },
      };
      tokenizer.html = (src) => {
        const name = /^ {0,3}<\/?([a-z][a-z0-9_-]*)(?=[\s/>])/i.exec(src)?.[1];
        if (!name || !tags.names.has(name.toLowerCase())) return false;
        return;
      };
      tokenizer.table = tagTable(tags);
    }
  }
  if (Object.keys(tokenizer).length) extension.tokenizer = tokenizer;
  return grammar;
}
