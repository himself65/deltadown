// Use the public examples with the stock GFM lexer of Marked as oracle. This tests token parity,
// not the HTML fixtures.

import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
import { loadExamples } from './examples.ts';

for (const { file, examples } of await loadExamples()) {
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
