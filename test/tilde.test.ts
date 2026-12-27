import assert from 'node:assert/strict';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { test } from 'vitest';

test('literal estimates and paths remain available to later deletion, URL and entity syntax', () => {
  for (const suffix of ['~', 'm~', ' www.example.org', ' &#45;', ' __bold__', ' 中文', '\n---']) {
    const stream = createIncrementalLexer();
    const start = 'Load file_name.ts at ~5';
    const first = stream.write(start);
    const before = stream.stats;
    const more = ' ms & retry in ~10';
    const second = stream.write(more);
    assert.equal(stream.stats.literals, before.literals + 1);
    let all = start + more;
    for (const unit of suffix) {
      all += unit;
      assert.deepStrictEqual(stream.write(unit), marked.lexer(all));
    }
    assert.deepStrictEqual(first, marked.lexer(start));
    assert.deepStrictEqual(second, marked.lexer(start + more));
  }
});
