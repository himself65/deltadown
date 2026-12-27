import type { MarkedExtension, TokensList } from 'marked';

export interface LexerStats {
  /** Number of nonempty writes since reset. */
  writes: number;
  lexCalls: number;
  /** UTF-16 units sent to Marked, including repeated table headers. */
  lexUnits: number;
  /** Direct inline passes on a paragraph suffix. Counted separately from block calls. */
  inlineCalls: number;
  inlineUnits: number;
  /** Writes requiring a pass over the entire source, including the initial write. */
  full: number;
  /** Writes routed to the stock lexer for cross-block state. */
  fallback: number;
  /** Successful writes containing simple blank-separated literal paragraphs. */
  paragraphs: number;
  tables: number;
  /** UTF-16 units sent directly to Marked's table recognition rule. */
  tableUnits: number;
  literals: number;
}

export interface IncrementalLexer {
  /** Append unmodified source text. Treat returned snapshots and children as immutable. */
  write(chunk: string): TokensList;
  /** Accept a complete source snapshot. A non-append edit starts a fresh stream. */
  update(source: string): TokensList;
  /** Read the current result without another pass. */
  end(): TokensList;
  reset(): void;
  readonly stats: Readonly<LexerStats>;
  /** Install on one dedicated Marked instance per stream. */
  readonly extension: MarkedExtension;
}
