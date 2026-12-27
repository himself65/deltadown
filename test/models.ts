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
interface ListStep {
  chunk: number[];
  raw: number[];
  spacer: number[];
}

function checkList(steps: ListStep[]) {
  const list = createIncrementalLexer();
  let src = '- A';
  list.write(src);
  for (const step of steps) {
    const chunk = decode(step.chunk);
    src += chunk;
    const snapshot = list.write(chunk);
    assert.deepStrictEqual(snapshot, marked.lexer(src));
    assert.equal(tokenAt(snapshot, 0, 'list').raw, decode(step.raw));
    assert.equal(snapshot[1]?.raw ?? '', decode(step.spacer));
    assert.equal(list.stats.lexCalls, 1);
  }
}

let prefixes = 0;
let listStreams = 0;
let listPrefixes = 0;
const vectors = stdout.trim().split('\n');
for (const line of vectors) {
  const steps: Step[] | { list: ListStep[] } = JSON.parse(line);
  if (!Array.isArray(steps)) {
    checkList(steps.list);
    listStreams++;
    listPrefixes += steps.list.length;
    continue;
  }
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
assert.equal(listStreams, 128);
assert.equal(vectors.length - listStreams, 256);
console.log(
  `Lean / bundled JS / Marked agree on ${prefixes} prefixes of ${vectors.length - listStreams} table/fence streams and ${listPrefixes} prefixes of ${listStreams} list streams.`,
);
