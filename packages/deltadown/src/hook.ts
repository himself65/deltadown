import {
  getDefaults,
  Hooks,
  Lexer,
  type MarkedExtension,
  type MarkedOptions,
  type TokensList,
} from 'marked';

import { RenderCache, type RenderTail, SnapshotRenderer } from './render.js';

// A host can load its own copy of Marked. Compare hooks with that copy's
// defaults, never with overrides on a consumer's subclass or instance.
function hookDefaults(hooks: MarkedOptions['hooks']): typeof Hooks.prototype {
  if (!hooks || hooks instanceof Hooks) return Hooks.prototype;
  const host = Object.getPrototypeOf(hooks) as Hooks | null;
  return host &&
    Object.hasOwn(host, 'provideLexer') &&
    Object.hasOwn(host.constructor, 'passThroughHooks')
    ? host
    : Hooks.prototype;
}

export function extensionFor(
  update: (source: string) => TokensList,
  /** The block that is still open. Without it, Marked writes the complete HTML by itself. */
  current: (() => RenderTail | undefined) | undefined,
  configured?: () => MarkedOptions,
): MarkedExtension {
  let cache: RenderCache | undefined;
  return {
    hooks: {
      provideLexer(block) {
        // oxlint-disable-next-line typescript/unbound-method -- A static method that does not use `this`.
        if (!block && !configured) return Lexer.lexInline;
        return (input, options) => {
          const o = options ?? getDefaults();
          const defaults = hookDefaults(o.hooks);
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
            o.hooks?.provideParser !== defaults.provideParser ||
            o.hooks.processAllTokens !== defaults.processAllTokens ||
            o.hooks.emStrongMask !== defaults.emStrongMask
          ) {
            return block ? Lexer.lex(input, o) : Lexer.lexInline(input, o);
          }
          // Install only the private grammar's renderers on these fresh
          // call options. Existing third-party extensions delegate above.
          const syntax = configured?.();
          if (syntax?.extensions) Object.assign(o, { extensions: syntax.extensions });
          if (!block) return (syntax?.hooks?.provideLexer(false) ?? Lexer.lexInline)(input, syntax);
          const tokens = update(input);
          // Marked creates fresh options per parse call. Never install this
          // renderer on the shared instance or on a caller's custom options.
          if (
            current &&
            o.hooks.postprocess === defaults.postprocess &&
            o.hooks.preprocess === defaults.preprocess
          ) {
            cache ??= new RenderCache();
            Object.assign(o, { renderer: new SnapshotRenderer(cache, current) });
          }
          return tokens;
        };
      },
    },
  };
}
