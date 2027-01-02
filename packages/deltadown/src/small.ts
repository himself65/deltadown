import { getDefaults, type Links, Marked, type MarkedOptions, type TokensList } from 'marked';
import { canResume, splitAt } from './boundaries.js';
import { type Engine, noStats, type StreamState } from './engine.js';
import type { Grammar } from './grammar.js';
import { appendPrefix, detach, equal, hasPrefix, isToken, retain } from './snapshot.js';
import { BlockLexer, lexWhole, sharedAllowance } from './spans.js';
import type { LexerStats } from './types.js';

/** The items before the last one keep their identity while their list grows. */
function retainItems(previous: TokensList, count: number, suffix: TokensList): void {
  const i = suffix.findIndex((token, i) => token !== previous[count + i]);
  const [old, list] = [previous[count + i], suffix[i]];
  if (!isToken(old, 'list') || !isToken(list, 'list')) return;
  for (const [n, item] of list.items.entries()) {
    const before = old.items[n];
    if (!before || !equal(before, item)) return;
    list.items[n] = before;
  }
}

/**
 * The stream of the first moments, until the fast paths are there. Blocks that no later text can
 * change are final here too, but the block at the end is read again with every write.
 */
export function createSmallStream(grammar?: Grammar): Engine & { state(): StreamState } {
  let options: MarkedOptions;
  let stats: LexerStats;
  let source: string;
  let normalizedLength: number;
  let firstBracket: number;
  let snapshot: TokensList;
  let count: number;
  let tail: string;
  let links: Links | undefined;
  let failed: boolean;
  let recovering: boolean;
  let previousCR: boolean;
  let bracket: boolean;

  function clear(): void {
    options = grammar ? new Marked(grammar.extension).defaults : getDefaults();
    tail = '';
    normalizedLength = 0;
    firstBracket = Infinity;
    count = 0;
    links = undefined;
    failed = recovering = previousCR = bracket = false;
  }

  const noTokens = () => new BlockLexer(getDefaults()).tokens;
  // An update that runs out of stack shows this list, because it cannot make one.
  const nothing = noTokens();

  // What can throw comes before all changes, so that the old text keeps its tokens.
  function reset(): void {
    const counters = noStats();
    const empty = noTokens();
    clear();
    source = '';
    stats = counters;
    snapshot = empty;
  }

  function lex(): TokensList {
    if (tail.length === normalizedLength) stats.full++;
    stats.lexCalls++;
    stats.lexUnits += tail.length;
    const lexer = new BlockLexer(options);
    if (links) Object.assign(lexer.tokens.links, links);
    const tokens = lexer.lex(tail);
    stats.plainJobs += lexer.plainJobs;
    stats.spanJobs += lexer.spanJobs;
    return tokens;
  }

  function write(chunk: string): TokensList {
    if (typeof chunk !== 'string') throw new TypeError('Expected a string chunk');
    // An error leaves the new text, and the next write starts again with all of it.
    source += chunk;
    if (failed) {
      clear();
      chunk = source;
    }
    if (!chunk) return snapshot;
    failed = true;
    try {
      apply(chunk);
      failed = false;
    } catch (error) {
      if (error !== sharedAllowance) throw error;
      snapshot = lexWhole(source, options, stats, snapshot);
    }
    return snapshot;
  }

  function apply(chunk: string): void {
    stats.writes++;
    // The same normalization as in Marked.
    if (previousCR && chunk.startsWith('\n')) chunk = chunk.slice(1);
    previousCR = chunk.endsWith('\r');
    if (!chunk) return;
    if (chunk.includes('\r')) chunk = chunk.replace(/\r\n?/g, '\n');
    if (firstBracket === Infinity) {
      const index = chunk.indexOf('[');
      if (index >= 0) firstBracket = normalizedLength + index;
    }
    normalizedLength += chunk.length;
    // What could be a definition belongs to the whole document.
    recovering ||=
      firstBracket < Infinity && (chunk.includes(']:') || (bracket && chunk.startsWith(':')));
    bracket = chunk.endsWith(']');
    if (recovering) {
      stats.fallback++;
      links = undefined;
      count = 0;
      tail = source.replace(/\r\n?/g, '\n');
    } else tail += chunk;

    const local = lex();
    retain(snapshot, count, local);
    retainItems(snapshot, count, local);
    snapshot = appendPrefix(snapshot, count, local);
    const cut = splitAt(local, tail);
    if (recovering) {
      if (!canResume(local, cut, tail)) return;
      recovering = false;
      if (Object.keys(snapshot.links).length) links = snapshot.links;
    }
    count += cut.index;
    tail = tail.slice(cut.offset);
  }

  function update(input: string): TokensList {
    if (typeof input !== 'string') throw new TypeError('Expected a string snapshot');
    if (hasPrefix(input, source)) write(source ? detach(input.slice(source.length)) : input);
    else {
      const before = snapshot;
      try {
        reset();
        write(input);
      } catch (error) {
        snapshot = nothing;
        source = input;
        failed = true;
        throw error;
      }
      retain(before, 0, snapshot);
      retainItems(before, 0, snapshot);
    }
    source = input;
    return snapshot;
  }

  reset();
  return {
    write,
    update,
    reset,
    end: () => snapshot,
    stats: () => stats,
    options: () => options,
    open: () => undefined,
    state: () => ({
      options,
      stats,
      source,
      normalizedLength,
      firstBracket,
      snapshot,
      count,
      tail,
      links,
      failed,
      recovering,
      previousCR,
      bracket,
    }),
  };
}
