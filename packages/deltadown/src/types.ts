import type { MarkedExtension, TokensList } from 'marked';

export interface LexerStats {
  /** Number of nonempty writes since reset. */
  writes: number;
  lexCalls: number;
  /** UTF-16 units sent to Marked, including repeated table headers. */
  lexUnits: number;
  /** Plain inline jobs completed locally inside Marked’s block queue. */
  plainJobs: number;
  /** Simple formatted jobs completed locally inside the block queue. */
  spanJobs: number;
  /** Direct inline calls for suffixes, cells and reference updates. */
  inlineCalls: number;
  inlineUnits: number;
  /** Whole-source block calls to Marked. Local scans are excluded. */
  full: number;
  /** Writes requiring cross-block reference recovery, including selective rebindings. */
  fallback: number;
  /** Recoveries that reused the stable block structure. */
  rebindings: number;
  /** Successful writes containing simple blank-separated literal paragraphs. */
  paragraphs: number;
  tables: number;
  /** UTF-16 units sent directly to Marked's table recognition rule. */
  tableUnits: number;
  literals: number;
}

export interface IncrementalLexer {
  /**
   * False if the installed version of Marked is none that the fast paths know. Every write then
   * gives the complete text to Marked. The tokens are the same, but long texts take longer.
   */
  readonly incremental: boolean;
  /** Append unmodified source text. Treat returned snapshots and children as immutable. */
  write(chunk: string): TokensList;
  /** Accept a complete source snapshot. An edit can retain blocks before a verified boundary. */
  update(source: string): TokensList;
  /** Read the current result without another pass. */
  end(): TokensList;
  reset(): void;
  readonly stats: Readonly<LexerStats>;
  /** Install on one dedicated Marked instance per stream. */
  readonly extension: MarkedExtension;
}
