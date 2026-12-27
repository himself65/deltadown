// Finite implementation check. The universal model statements live in proofs/.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { tokenAt } from './tokens.ts';

interface Step {
  chunk: number[];
  raw: number[];
  rows: number[][];
  code: number[];
}
const tableHeader = '| value |\n| --- |\n';
const fenceHeader = '~~~text\n';
const decode = (units: number[]) => String.fromCharCode(...units);
const stdout = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'Vectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    maxBuffer: 8 * 1024 * 1024,
  },
);
let prefixes = 0;
const vectors = stdout.trim().split('\n');
for (const line of vectors) {
  const steps: Step[] = JSON.parse(line);
  const table = createIncrementalLexer();
  const fence = createIncrementalLexer();
  table.write(tableHeader);
  fence.write(fenceHeader);
  let body = '';
  let changes = 0;
  let previous = '';
  for (const step of steps) {
    const chunk = decode(step.chunk);
    body += chunk;
    const t = table.write(chunk);
    const f = fence.write(chunk);
    assert.deepStrictEqual(t, marked.lexer(tableHeader + body));
    assert.deepStrictEqual(f, marked.lexer(fenceHeader + body));
    const token = tokenAt(t, 0, 'table');
    const code = tokenAt(f, 0, 'code');
    assert.equal(token.raw, tableHeader + decode(step.raw));
    assert.deepStrictEqual(
      token.rows.map((row) => row[0]?.text),
      step.rows.map(decode),
    );
    assert.equal(code.raw, fenceHeader + decode(step.raw));
    assert.equal(code.text, decode(step.code));
    if (previous !== decode(step.raw)) changes++;
    previous = decode(step.raw);
    assert.equal(table.stats.tables, changes);
    assert.equal(fence.stats.literals, changes);
    prefixes++;
  }
  assert.ok(changes > 0);
}
assert.equal(vectors.length, 256);
console.log(
  `Lean / bundled JS / Marked agree on ${prefixes} prefixes of ${vectors.length} streams in both contexts.`,
);
