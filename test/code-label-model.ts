import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'CodeLabelVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
  },
)
  .trim()
  .split('\n');
let accepted = 0;
for (const row of rows) {
  const { raw, accept }: { raw: number[]; accept: boolean } = JSON.parse(row);
  const code = String.fromCharCode(...raw);
  assert.ok(code.includes(']:'));
  if (accept) accepted++;
  for (const nl of ['\n', '\r\n']) {
    const stream = createIncrementalLexer();
    const input = `${code}\n\nNext`.replaceAll('\n', nl);
    const before = stream.write(input);
    const expected = marked.lexer(input);
    assert.deepStrictEqual(before, expected);
    const calls = stream.stats.full;
    assert.deepStrictEqual(stream.write(' word'), marked.lexer(`${input} word`));
    assert.equal(stream.stats.full - calls, Number(!accept), code);
    if (accept) assert.equal(before[0], stream.end()[0]);
    assert.deepStrictEqual(before, expected);
  }
}
assert.equal(rows.length, 84);
assert.ok(accepted > 0 && accepted < rows.length);
console.log(
  `Lean / bundled JS / Marked agree on ${rows.length} code-label cases, ${accepted} local witnesses, both LF and CRLF.`,
);
