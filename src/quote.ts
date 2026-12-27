import type { Tokens } from 'marked';
import type { IncrementalLexer } from './types.js';

type Position = 'pending' | 'marker' | 'body';

export interface OpenQuote {
  kind: 'quote';
  token: Tokens.Blockquote;
  position: Position;
  child?: IncrementalLexer;
}

// A single marked line per physical line. Reject the entire delta
// before updating the child if the quote grammar becomes ambiguous.
function project(position: Position, chunk: string) {
  if (/[\t\r<[\u2028\u2029]/.test(chunk)) return;
  let delta = '';
  let i = 0;
  while (i < chunk.length) {
    if (position === 'pending') {
      if (chunk[i] !== '>') return;
      delta += '\n';
      position = 'marker';
      if (++i === chunk.length) break;
    }
    if (position === 'marker' && chunk[i] === ' ') i++;
    const lf = chunk.indexOf('\n', i);
    const line = lf === -1 ? chunk.slice(i) : chunk.slice(i, lf);
    if (line.includes('>')) return;
    delta += line;
    if (lf === -1) {
      position = 'body';
      break;
    }
    position = 'pending';
    i = lf + 1;
  }
  return { position, delta };
}

export function classifyQuote(token: Tokens.Blockquote): OpenQuote | undefined {
  if (token.raw[0] !== '>') return;
  const first = project('marker', token.raw.slice(1));
  if (first?.delta !== token.text) return;
  return { kind: 'quote', token, position: first.position };
}

export function extendQuote(
  state: OpenQuote,
  chunk: string,
  create: () => IncrementalLexer,
): OpenQuote | undefined {
  const projected = project(state.position, chunk);
  if (!projected) return;
  const { position, delta } = projected;
  const raw = state.token.raw + chunk;
  if (!delta) return { ...state, position, token: { ...state.token, raw } };
  const text = state.token.text + delta;
  // Marked lexes the body as a top-level document. Seed the child only
  // on its first visible append, never on the write that parsed the parent.
  const child = state.child ?? create();
  const tokens = child.write(state.child ? delta : text).slice();
  return { kind: 'quote', position, child, token: { type: 'blockquote', raw, text, tokens } };
}
