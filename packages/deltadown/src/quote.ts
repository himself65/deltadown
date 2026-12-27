import type { Token, Tokens } from 'marked';
import { endsInOpenTag } from './tag-context.js';
import type { IncrementalLexer } from './types.js';

type Position = 'pending' | 'marker' | 'body';

export interface OpenQuote {
  kind: 'quote';
  token: Tokens.Blockquote;
  position: Position;
  child?: IncrementalLexer;
}

// Every physical line has its own marker. Marked removes it with at most
// one space and reads the rest as a document, so the child accepts any
// other text. A tab can expand, and a line separator starts a line only
// for the rule that removes the markers.
function project(position: Position, chunk: string) {
  if (/[\t\r\u2028\u2029]/.test(chunk)) return;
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
    delta += lf === -1 ? chunk.slice(i) : chunk.slice(i, lf);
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
  if (!token.raw.startsWith('>')) return;
  const first = project('marker', token.raw.slice(1));
  if (first?.delta !== token.text) return;
  return { kind: 'quote', token, position: first.position };
}

export function extendQuote(
  state: OpenQuote,
  chunk: string,
  create: (text: string, blocks: Token[]) => IncrementalLexer,
): OpenQuote | undefined {
  const projected = project(state.position, chunk);
  if (!projected) return;
  const { position, delta } = projected;
  const raw = state.token.raw + chunk;
  let { child } = state;
  let { text, tokens } = state.token;
  if (delta) {
    text += delta;
    // Marked lexes the body as a top-level document. The caller has already
    // checked for definitions, which belong to the whole document.
    child ??= create(state.token.text, tokens.slice());
    tokens = child.write(delta).slice();
  }
  // The final LF belongs to raw only, and the child has not seen it. In a
  // heading, a cell or before an empty line it ends an unfinished tag.
  if (position === 'pending' && endsInOpenTag(tokens)) return;
  return { kind: 'quote', position, child, token: { type: 'blockquote', raw, tokens, text } };
}
