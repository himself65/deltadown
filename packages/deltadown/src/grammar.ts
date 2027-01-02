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
  /**
   * End bare URLs at full-width punctuation, and let one that starts with `www.` follow a CJK
   * character or full-width punctuation without a space.
   */
  cjkUrlBoundary?: boolean;
  /**
   * Formulas: `$$…$$`, `\\(…\\)` and `\\[…\\]`. `$…$` is a formula with `singleDollar` only, because
   * a dollar sign is often a price.
   */
  math?: boolean | { singleDollar?: boolean };
  /** Footnotes: `[^1]` in the text and `[^1]: The note.` */
  footnotes?: boolean;
}

const marks = '。．，、？！：；（）【】「」『』〈〉《》“”‘’［］～…—';
const punctuation = new RegExp(`[${marks}]`);
const letters = '\\p{Script=Han}\\p{Script=Hiragana}\\p{Script=Katakana}\\p{Script=Hangul}ー';
const wwwAfterCjk = new RegExp(`(?<=[${letters}${marks}])www\\.`, 'u');
const wwwInWord = new RegExp(`[^\\s*_~(${letters}${marks}]$`, 'u');
const wwwUrl = /^www\.(?![A-Za-z0-9._+-]*@)/;
const nameAtEnd = /(?<![\w.+-])[\w.+-]+$/;

// Only the stock bare-URL rule is affected. Explicit link destinations
// and angle autolinks keep punctuation that belongs to their URL.
const url: TokenizerObject['url'] = function (src) {
  const text = this.rules.inline.url.exec(src)?.[0];
  if (!text) return false;
  const end = text.search(punctuation);
  if (end < 1 || /[\s<]/.test(text.slice(0, end))) return false;
  return this.url(text.slice(0, end));
};

// GFM allows "www." only after white space and a few marks, so the text before it runs on. End the
// text there, and the rule for bare URLs reads what follows. No cut of the incremental paths is
// directly before a "w" within a text, so they always see the character before it.
// Before an address with "@", Marked reads the text in steps of one character if a rule is replaced.
// A step can end before the "www." of a word such as "awww.", which is not the start of a URL.
const inlineText: TokenizerObject['inlineText'] = function (src) {
  // Almost all text is without these. Reading it here too would double the work.
  if (!src.includes('www.') && !(src.includes('\\') && src.includes('@'))) return false;
  const text = this.rules.inline.text.exec(src)?.[0];
  if (!text) return false;
  // Since 18.4.5, Marked ends the text before an address with an escape in its name, such as
  // "john\_doe@example.com", but only if both rules are its own. Here the text runs on to the first
  // "_" or backslash of the name, where the rule for bare URLs matches the rest of an address only.
  if (/[_\\]/.test(src.charAt(text.length))) {
    const at = text.search(nameAtEnd);
    if (at > 0 && this.rules.inline.url.exec(src.slice(text.length)))
      return this.inlineText(text.slice(0, at));
  }
  if (
    src.startsWith('www.', text.length) &&
    wwwInWord.test(text) &&
    wwwUrl.test(src.slice(text.length))
  )
    return this.inlineText(src.slice(0, text.length + 4));
  if (!text.includes('www.')) return false;
  const at = text.search(wwwAfterCjk);
  return at > 0 && this.inlineText(text.slice(0, at));
};

export interface Grammar {
  extension: MarkedExtension;
  tags?: TagGrammar;
  cjk?: boolean;
  doubleTilde?: boolean;
  urlBreak?: RegExp;
}

export function compileGrammar(options: MarkdownOptions): Grammar {
  const extension: MarkedExtension = {};
  const { cjkEmphasis, singleTilde, cjkUrlBoundary } = options;
  const grammar: Grammar = { extension, cjk: !!cjkEmphasis };
  const tokenizer: TokenizerObject = cjkEmphasis ? { ...markedCjkFriendly().tokenizer } : {};
  if (singleTilde === false) {
    grammar.doubleTilde = true;
    const underlying = tokenizer.del;
    tokenizer.del = function (src, masked, before) {
      if (src.startsWith('~') && src[1] !== '~') return;
      return underlying ? underlying.call(this, src, masked, before) : false;
    };
  }
  if (cjkUrlBoundary) {
    grammar.urlBreak = punctuation;
    Object.assign(tokenizer, { url, inlineText });
  }
  if (options.tags) {
    const tags = new TagGrammar(options.tags);
    if (tags.names.size) {
      grammar.tags = tags;
      extension.extensions = [tagContext(tags), tagExtension(tags)];
      extension.hooks = {
        provideLexer(block) {
          // oxlint-disable-next-line typescript/unbound-method -- A static method that does not use `this`.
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
