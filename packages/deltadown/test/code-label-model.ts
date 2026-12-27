import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';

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
let skipped = 0;
let resumed = 0;
for (const row of rows) {
  const { raw, accept, detect } = JSON.parse(row) as {
    raw: number[];
    accept: boolean;
    detect: boolean;
  };
  const code = String.fromCharCode(...raw);
  assert.ok(code.includes(']:'));
  if (accept) accepted++;
  if (!detect) skipped++;
  else if (accept) resumed++;
  for (const nl of ['\n', '\r\n']) {
    const stream = createIncrementalLexer();
    const input = `${code}\n\nNext`.replaceAll('\n', nl);
    const before = stream.write(input);
    const expected = marked.lexer(input);
    assert.deepStrictEqual(before, expected);
    assert.equal(stream.stats.fallback, Number(detect), code);
    const calls = stream.stats.full;
    assert.deepStrictEqual(stream.write(' word'), marked.lexer(`${input} word`));
    assert.equal(stream.stats.full - calls, Number(detect && !accept), code);
    if (accept || !detect) assert.equal(before[0], stream.end()[0]);
    assert.deepStrictEqual(before, expected);
  }
}
assert.equal(rows.length, 84);
assert.equal(accepted, 30);
assert.equal(skipped, 39);
assert.equal(resumed, 14);
console.log(
  `Lean / bundled JS / Marked agree on ${String(rows.length)} code-label cases, ${String(accepted)} local witnesses, ${String(skipped)} filtered before recovery, ${String(resumed)} additional resumptions, both LF and CRLF.`,
);
