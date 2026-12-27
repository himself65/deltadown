// Use the public input strings from the Marked 18.1.2 test tree, with its
// stock GFM lexer as oracle. This tests token parity, not its HTML fixtures.

import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';

function isExample(input: unknown): input is { markdown: string; example: number } {
  return (
    typeof input === 'object' &&
    input !== null &&
    'markdown' in input &&
    typeof input.markdown === 'string' &&
    'example' in input &&
    typeof input.example === 'number'
  );
}

const revision = '5beecae42b0beb07eaccc3a732560f56867a8301';
const sources = {
  'commonmark.0.31.2': '74607b9ed83b756efc75dd96ff7ca4c509ddb4eeea75c8d1467dc15dbce6bac5',
  'gfm.0.29': '586744ab8f12b35e6c6d4e351e49141540ed17bb3810195e71a5c505bb3b1729',
};
for (const [file, digest] of Object.entries(sources)) {
  const url =
    'https://raw.githubusercontent.com/markedjs/marked/' +
    revision +
    '/test/specs/gfm/' +
    file +
    '.json';
  const res = await fetch(url);
  if (!res.ok) throw new Error(res.statusText);
  const text = await res.text();
  assert.equal(createHash('sha256').update(text).digest('hex'), digest);
  const examples = JSON.parse(text) as unknown;
  assert.ok(Array.isArray(examples) && examples.length > 0 && examples.every(isExample));
  let checks = 0;
  for (const { markdown, example } of examples) {
    for (const lead of ['', '# Title\n\n']) {
      const stream = createIncrementalLexer();
      let prefix = lead;
      stream.write(lead);
      for (const char of `${markdown}\n\nAfter`) {
        prefix += char;
        assert.deepStrictEqual(
          stream.write(char),
          marked.lexer(prefix),
          `${file} #${String(example)} ${JSON.stringify(prefix)}`,
        );
        checks++;
      }
    }
  }
  console.log({ file, examples: examples.length, checks });
}
