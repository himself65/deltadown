import './source.ts';
import { createIncrementalLexer } from 'deltadown';
import type { Engine } from '../src/engine.ts';

const { createSmallStream } = await import('../src/small.ts');
const { createFastStream } = await import('../src/fast.ts');

export type Calls = Pick<Engine, 'write' | 'update' | 'reset' | 'end' | 'stats'>;

/**
 * All streams of the library. A browser starts with the small one, and the one with all fast paths
 * takes over between two calls: in `both` before the call with this number. Ask for the stream
 * before each call.
 */
export function engines(change: number): Record<'fast' | 'small' | 'both', () => Calls> {
  const lexer = createIncrementalLexer();
  const fast = { ...lexer, stats: () => lexer.stats };
  const [small, before] = [createSmallStream(), createSmallStream()];
  let after: Calls | undefined;
  let left = change;
  return {
    fast: () => fast,
    small: () => small,
    both: () => {
      if (!left--) after = createFastStream(undefined, before.state());
      return after ?? before;
    },
  };
}
