import { Lexer, Marked, type MarkedExtension } from 'marked';
import { compileGrammar, type MarkdownOptions } from './grammar.js';
import { createStream } from './stream.js';
import type { IncrementalLexer } from './types.js';
import { beforeBlocks, syntaxExtension, syntaxOf, withSyntax } from './with-syntax.js';

export {
  type FootnoteReferenceToken,
  type FootnoteToken,
  isFootnote,
  isFootnoteReference,
  isMath,
  type MathToken,
} from './atoms.js';
export type { MarkdownOptions } from './grammar.js';
export { isPendingTag, isTag, type PendingTag, type TagRules, type TagToken } from './tags.js';
export type { IncrementalLexer, LexerStats } from './types.js';

/** Create an isolated stream for stock GFM or a declarative grammar. Snapshots share immutable subtrees. */
export function createIncrementalLexer(settings?: MarkdownOptions): IncrementalLexer {
  const grammar = settings && compileGrammar(settings);
  const stream = createStream(grammar);
  const syntax = settings && syntaxOf(settings);
  if (!syntax) return stream;
  return withSyntax(stream, syntax, new Marked(syntaxExtension(settings)).defaults, () =>
    createIncrementalLexer({ ...settings, footnotes: false }),
  );
}

/** A stateless Marked extension for one-shot parsing with the same grammar. */
export function createMarkdownExtension(options: MarkdownOptions): MarkedExtension {
  if (!syntaxOf(options)) return compileGrammar(options).extension;
  const extension = syntaxExtension(options);
  const inline = extension.hooks?.provideLexer;
  return {
    ...extension,
    extensions: [...(extension.extensions ?? []), ...beforeBlocks],
    hooks: {
      provideLexer(block) {
        if (block) return (source) => createIncrementalLexer(options).write(source);
        // oxlint-disable-next-line typescript/unbound-method -- A static method that does not use `this`.
        return inline?.call(this, false) ?? Lexer.lexInline;
      },
    },
  };
}
