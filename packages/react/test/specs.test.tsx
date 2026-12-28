import { createHash } from 'node:crypto';
import { marked, type Token, type Tokens } from 'marked';
import { renderToStaticMarkup } from 'react-dom/server';
import { expect, test } from 'vitest';
import { normal } from '../../deltadown/test/html.js';
import { Markdown } from '../src/index.js';

// The examples of the CommonMark and GFM specifications, from the test tree of Marked 18.1.2.
// They are fetched, so they only run with `pnpm run test:specs`.
const revision = '5beecae42b0beb07eaccc3a732560f56867a8301';
const url = `https://raw.githubusercontent.com/markedjs/marked/${revision}/test/specs/gfm`;

function hasHtml(token: Token): boolean {
  if (token.type === 'html') return true;
  const { header, rows } = token as Tokens.Table;
  const cells = token.type === 'table' ? [...header, ...rows.flat()] : [];
  const parts: { tokens?: Token[] | undefined }[] = [
    token as Tokens.Generic,
    ...(token.type === 'list' ? (token as Tokens.List).items : cells),
  ];
  return parts.some(({ tokens }) => tokens?.some(hasHtml));
}

test.runIf(process.env.SPECS).each([
  ['commonmark.0.31.2', '74607b9ed83b756efc75dd96ff7ca4c509ddb4eeea75c8d1467dc15dbce6bac5'],
  ['gfm.0.29', '586744ab8f12b35e6c6d4e351e49141540ed17bb3810195e71a5c505bb3b1729'],
])('draws the examples of %s like Marked', async (name, digest) => {
  const source = await (await fetch(`${url}/${name}.json`)).text();
  expect(createHash('sha256').update(source).digest('hex')).toBe(digest);
  let compared = 0;
  for (const { markdown } of JSON.parse(source) as { markdown: string }[]) {
    // Raw HTML is shown as text, and some links go to applications.
    if (marked.lexer(markdown).some(hasHtml)) continue;
    if (/xmpp:|irc:|scheme:|a\+b\+c:|localhost:|\\\)\\:/.test(markdown)) continue;
    const drawn = renderToStaticMarkup(
      <Markdown parseIncompleteMarkdown={false} components={{ img: 'img' }}>
        {markdown}
      </Markdown>,
    );
    expect(normal(drawn), markdown).toBe(normal(marked.parse(markdown) as string));
    compared++;
  }
  console.log(name, 'compared', compared);
});
