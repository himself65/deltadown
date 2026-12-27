import { createIncrementalLexer } from './.vecto-hawk/hawk/markdown.ts';

// Preserve the upstream API's plain Token[] result, including the absent links map.
export async function create() {
  const lexer = await createIncrementalLexer();
  return { write: lexer.append, end: lexer.reparse };
}
