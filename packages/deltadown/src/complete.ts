import { getDefaults, Lexer, Marked, type MarkedExtension, type TokensList } from 'marked';
import { noStats } from './engine.js';
import { extensionFor } from './hook.js';
import { hasPrefix } from './snapshot.js';
import { lexWhole } from './spans.js';
import type { IncrementalLexer, LexerStats } from './types.js';

/**
 * A stream for a version of Marked that the fast paths do not know. It gives the complete text to
 * Marked with every write and assumes nothing about its grammar.
 */
export function createCompleteStream(grammar?: MarkedExtension): IncrementalLexer {
  const options = grammar ? new Marked(grammar).defaults : getDefaults();
  let stats: LexerStats;
  let source: string;
  let snapshot: TokensList;
  /** The text of the snapshot. It differs from the source only after an error. */
  let shown: string;

  function clear(): void {
    stats = noStats();
    snapshot = new Lexer(options).tokens;
    shown = '';
  }

  function read(): TokensList {
    if (source === shown) return snapshot;
    if (!hasPrefix(source, shown)) clear();
    if (source) {
      stats.writes++;
      snapshot = lexWhole(source, options, stats, snapshot);
      shown = source;
    }
    return snapshot;
  }

  // Each of these first takes the new text. If anything throws after that, the next call reads it.
  function reset(): void {
    source = '';
    clear();
  }

  function write(chunk: string): TokensList {
    if (typeof chunk !== 'string') throw new TypeError('Expected a string chunk');
    source += chunk;
    return read();
  }

  function update(input: string): TokensList {
    if (typeof input !== 'string') throw new TypeError('Expected a string snapshot');
    source = input;
    return read();
  }

  reset();
  return {
    incremental: false,
    write,
    update,
    reset,
    end: () => snapshot,
    get stats() {
      return { ...stats };
    },
    extension: extensionFor(update, undefined, grammar && (() => options)),
  };
}
