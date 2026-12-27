import { fetchPinned } from './pinned-source.mjs';
import { Marked } from 'marked';

const root = new URL('./.mango/', import.meta.url);
export const revisions = { mango: 'juliopolycarpo/mangostudio/efa9a74c04bb84a2e6b3748d51c30731f1801dd3' };

await fetchPinned(root, revisions.mango, {
  'apps/frontend/src/lib/markdown-blocks.ts':
    '3c384c93b17d39bbc131fc7b3b90a8290d5dd934dfa45d3edbbe7727147063c6',
  'LICENSE':
    '20ed5e95936fd5ebc6e8a1199c9c1644aecf1ed3849f2db1d1af4a2db2d2e492',
});
const { IncrementalLexer, IncrementalBlockRenderer, definitionsOf } =
  await import(new URL('markdown-blocks.ts', root));

export function html() {
  const parser = new Marked();
  const lexer = new IncrementalLexer(parser.defaults);
  const renderer = new IncrementalBlockRenderer(parser);
  return { update: (source) => renderer.render(lexer.update(source)).join('') };
}

// The original API returns an array of tokens without the links property.
// Keep the array untouched. Measure its unadapted cost separately as well.
export function payload() {
  const lexer = new IncrementalLexer(new Marked().defaults);
  return { lexer, update: (source) => lexer.update(source).tokens };
}

export function tokens() {
  const stream = payload();
  return {
    update(source) {
      const raw = stream.update(source);
      return Object.assign(raw.slice(), { links: definitionsOf(raw) });
    },
  };
}
