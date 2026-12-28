import type { Links, MarkedOptions, TokensList } from 'marked';
import type { Grammar } from './grammar.js';
import type { RenderTail } from './render.js';
import type { LexerStats } from './types.js';

/** What reads the text of a stream. A stream can replace it between two writes. */
export interface Engine {
  write(chunk: string): TokensList;
  update(source: string): TokensList;
  reset(): void;
  end(): TokensList;
  stats(): LexerStats;
  options(): MarkedOptions;
  /** The block at the end, if its HTML can grow. */
  open(): RenderTail | undefined;
}

/** All that the small stream knows, for the fast one to go on. */
export interface StreamState {
  options: MarkedOptions;
  stats: LexerStats;
  /** The text as it came. */
  source: string;
  /** Length of the text with normalized line ends. */
  normalizedLength: number;
  firstBracket: number;
  snapshot: TokensList;
  /** `snapshot.slice(0, count)` is final. The other tokens belong to `tail`. */
  count: number;
  tail: string;
  /** The definitions in the final part. */
  links: Links | undefined;
  /** The last write threw an error, so the next one reads everything again. */
  failed: boolean;
  /** A definition can still change any part of the text. */
  recovering: boolean;
  previousCR: boolean;
  /** The text ends with a closing bracket. */
  bracket: boolean;
}

export type CreateEngine = (grammar?: Grammar, before?: StreamState) => Engine;

export function noStats(): LexerStats {
  return {
    writes: 0,
    lexCalls: 0,
    lexUnits: 0,
    plainJobs: 0,
    spanJobs: 0,
    inlineCalls: 0,
    inlineUnits: 0,
    paragraphs: 0,
    full: 0,
    fallback: 0,
    rebindings: 0,
    tables: 0,
    tableUnits: 0,
    literals: 0,
  };
}
