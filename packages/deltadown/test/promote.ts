import type { Token, Tokens } from 'marked';

const isBlock = (token: Token | undefined): token is Tokens.Text | Tokens.Paragraph =>
  token?.type === 'text' || token?.type === 'paragraph';

/** In a loose list the texts of an item are paragraphs. The first one has the box of a task. */
export function promote(item: Tokens.ListItem): Tokens.ListItem {
  const [box, first, ...more] = item.tokens;
  let { tokens } = item;
  if (box?.type === 'checkbox' && isBlock(first)) {
    const text = box.raw + first.text;
    tokens = [{ ...first, raw: box.raw + first.raw, text, tokens: [box, ...(first.tokens ?? [])] }];
    tokens.push(...more);
  }
  return {
    ...item,
    loose: true,
    tokens: tokens.map((token) =>
      token.type === 'text' ? { ...token, type: 'paragraph' } : token,
    ),
  };
}
