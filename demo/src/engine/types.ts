import type { LexerStats } from 'marked-incremental';

export interface Request {
  chunks: string[];
  mode: 'tokens' | 'html';
}

export interface Result {
  /** One cumulative time in milliseconds per received chunk, without a leading zero. */
  stock: number[];
  incremental: number[];
  /** UTF-16 units sent directly to Marked per write, including direct inline calls and table probes. */
  units: number[];
  /** First unequal prefix, numbered from 1. */
  mismatch: number | null;
  /** Counters for a single replay of the input. */
  stats: Readonly<LexerStats>;
  rounds: number;
  /** Fresh replays per measured round for each parser. */
  samples: { stock: number; incremental: number };
}

export type Response =
  | { type: 'progress'; completed: number; total: number }
  | { type: 'error'; message: string }
  | { type: 'result'; result: Result };
