import { getDefaults, Lexer, Marked, type MarkedExtension, type TokensList } from 'marked';
import { noStats } from './engine.js';
import { extensionFor } from './hook.js';
import { hasPrefix, retain } from './snapshot.js';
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
  let failed: boolean;

  function reset(): void {
    stats = noStats();
    source = '';
    snapshot = new Lexer(options).tokens;
    failed = false;
  }

  function read(): TokensList {
    stats.writes++;
    stats.full++;
    stats.lexCalls++;
    stats.lexUnits += source.length;
    // The source has the new text already, so the next write tries again after an error.
    failed = true;
    const tokens = new Lexer(options).lex(source);
    failed = false;
    // Equal blocks keep their identity, so a view does not draw them again.
    retain(snapshot, 0, tokens);
    snapshot = tokens;
    return snapshot;
  }

  function write(chunk: string): TokensList {
    if (typeof chunk !== 'string') throw new TypeError('Expected a string chunk');
    if (!chunk && !failed) return snapshot;
    source += chunk;
    return read();
  }

  function update(input: string): TokensList {
    if (typeof input !== 'string') throw new TypeError('Expected a string snapshot');
    if (input === source && !failed) return snapshot;
    if (!hasPrefix(input, source)) reset();
    source = input;
    return input ? read() : snapshot;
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
