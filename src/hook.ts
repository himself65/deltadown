import { getDefaults, Hooks, Lexer, type MarkedExtension, type TokensList } from 'marked';

export function extensionFor(update: (source: string) => TokensList): MarkedExtension {
  return {
    hooks: {
      provideLexer(block) {
        if (!block) return Lexer.lexInline;
        return (input, options) => {
          const o = options ?? getDefaults();
          // Custom syntax can change block boundaries, and token consumers
          // can mutate arrays shared by earlier snapshots.
          if (
            !o.gfm ||
            o.pedantic ||
            o.breaks ||
            o.tokenizer ||
            o.extensions ||
            o.walkTokens ||
            o.renderer ||
            !o.hooks ||
            o.hooks.provideParser !== Hooks.prototype.provideParser ||
            o.hooks.processAllTokens !== Hooks.prototype.processAllTokens ||
            o.hooks.emStrongMask !== Hooks.prototype.emStrongMask
          ) {
            return Lexer.lex(input, o);
          }
          return update(input);
        };
      },
    },
  };
}
