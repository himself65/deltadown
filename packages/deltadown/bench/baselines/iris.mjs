import { fetchPinned } from './pinned-source.mjs';
import { Marked } from 'marked';

const root = new URL('./.iris/', import.meta.url);
export const revisions = { iris: 'Ljh0107-L/Iris/3b6111488f477b5326999a6a0f02b469ad59ce4d' };

await fetchPinned(root, revisions.iris, {
  'app/renderer/src/markdown-blocks.js':
    '8c55ff14226f49c34bbdc2f32275d2fd0d71b68449d1505528fd1acbe83b843b',
  'LICENSE':
    '55f17dfda35e78db618b522857d7e501b988f6fd4e7af00d7403bfe7a8d31c5c',
});
const { markdownBlocks } = await import(new URL('markdown-blocks.js', root));

// Iris omits top-level space tokens. Its offsets refer to the returned,
// newline-normalized source. Never re-lex a gap or consult the oracle.
function snapshot({ source, blocks }) {
  const first = blocks[0];
  if (blocks.length === 1 && first.start === 0 && first.raw.length === source.length) {
    return first.tokens;
  }
  const tokens = [];
  let offset = 0;
  function gap(end) {
    if (end <= offset) return;
    const raw = source.slice(offset, end);
    if (/^[ \t\n]+$/.test(raw)) tokens.push({ type: 'space', raw });
  }
  for (const block of blocks) {
    gap(block.start);
    for (const token of block.tokens) tokens.push(token);
    offset = block.start + block.raw.length;
  }
  gap(source.length);
  // Fresh tail groups carry all definitions, including those in retained blocks.
  tokens.links = blocks.at(-1)?.tokens.links ?? Object.create(null);
  return tokens;
}

export function irisTokens(observe) {
  const parser = new Marked();
  // Count actual lex calls in the untimed audit only, scoped to this stream.
  if (observe) {
    parser.Lexer = class extends parser.Lexer {
      lex(text) {
        observe(text);
        return super.lex(text);
      }
    };
  }
  let state;
  return {
    update(source) {
      // false suppresses the UI-only "streaming" field on open fences.
      // Passing the prior state enables all of Iris' incremental paths.
      state = markdownBlocks(parser, source, state, false);
      return snapshot(state);
    },
  };
}
