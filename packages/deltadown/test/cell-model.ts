import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked, type Tokens, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Example {
  width: number;
  steps: {
    chunk: number[];
    raw: number[];
    completed: number;
    rows: { align: Tokens.TableCell['align']; text: number[] }[][];
  }[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'CellVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);
const decode = (units: number[]) => String.fromCharCode(...units);
let prefixes = 0;
let skippedProbes = 0;
let pendingHits = 0;
let formattedHits = 0;

function start(width: number) {
  const header = `|${'a|'.repeat(width)}\n|${[':---', ':---:', '---:', '---'].slice(0, width).join('|')}|\n`;
  const stream = createIncrementalLexer();
  const history: { actual: TokensList; expected: TokensList }[] = [];
  let source = '';

  function write(chunk: string) {
    source += chunk;
    const actual = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    history.push({ actual, expected });
    prefixes++;
    return tokenAt(actual, 0, 'table');
  }

  function finish() {
    assert.deepStrictEqual(stream.end(), marked.lexer(source));
    stream.reset();
    assert.deepStrictEqual(stream.end(), marked.lexer(''));
    for (const { actual, expected } of history) assert.deepStrictEqual(actual, expected);
  }

  return { stream, header, first: write(header), write, finish };
}

function checkReuse(before: Tokens.Table, after: Tokens.Table, completed: number) {
  for (const [index, old] of before.rows.entries()) {
    const current = after.rows[index];
    assert.ok(current);
    if (index < completed) {
      assert.strictEqual(current, old);
      continue;
    }
    let same = true;
    for (const [i, cell] of old.entries()) {
      if (cell.text !== current[i]?.text) same = false;
      else {
        assert.strictEqual(current[i], cell);
        pendingHits++;
      }
    }
    if (same) assert.strictEqual(current, old);
  }
  // New rows have no prior pending cell. A repeated formatted value
  // must come from the table-local cache, with the alignment intact.
  for (const row of after.rows.slice(before.rows.length)) {
    for (const [i, cell] of row.entries()) {
      const old = before.rows[0]?.[i];
      if (old?.text === cell.text && cell.tokens.some((token) => token.type !== 'text')) {
        assert.strictEqual(cell, old);
        formattedHits++;
      }
    }
  }
}

function replay({ width, steps }: Example) {
  const { stream, header, first, write, finish } = start(width);
  let before = first;
  let raw = '';
  let completed = 0;
  for (const step of steps) {
    const prior = stream.stats;
    const table = write(decode(step.chunk));
    const body = decode(step.raw);
    assert.equal(table.raw, header + body);
    assert.deepStrictEqual(
      table.rows.map((row) => row.map(({ align, text }) => ({ align, text }))),
      step.rows.map((row) => row.map(({ align, text }) => ({ align, text: decode(text) }))),
    );
    assert.equal(stream.stats.lexCalls, prior.lexCalls);
    assert.equal(stream.stats.tables - prior.tables, Number(body !== raw));
    const tail = body.slice(raw.lastIndexOf('\n') + 1);
    if (
      body !== raw &&
      tail
        .trimEnd()
        .split('\n')
        .every((line) => line.startsWith('|'))
    ) {
      assert.equal(stream.stats.tableUnits, prior.tableUnits);
      skippedProbes++;
    }
    if (body !== raw) checkReuse(before, table, completed);
    completed = step.completed;
    before = table;
    raw = body;
  }
  finish();
}

const examples = vectors.trim().split('\n');
for (const line of examples) replay(JSON.parse(line) as Parameters<typeof replay>[0]);
assert.equal(examples.length, 39);
assert.equal(prefixes, 387);
assert.ok(skippedProbes && pendingHits && formattedHits);
const modeled = prefixes;

// Interruptions and changed link dictionaries lie outside the open-table model.
for (const stop of [
  '# Heading',
  '~~~text',
  '- item',
  '> q',
  '|a\u2028b',
  '|a\u2029b',
  '\n[x]: /late',
]) {
  const { stream, write, finish } = start(2);
  const before = write('|**a**|[x]');
  const prior = stream.stats;
  const after = write(`\r\n${stop}`);
  // Marked 18.4.5 reads a row with a line separator as part of the table.
  const row = /[\u2028\u2029]/.test(stop);
  assert.equal(stream.stats.lexCalls > prior.lexCalls, !row);
  assert.equal(after.rows.length, row ? 2 : 1);
  if (stop.startsWith('\n')) {
    const link = after.rows[0]?.[1];
    assert.ok(link);
    assert.equal(tokenAt(link.tokens, 0, 'link').href, '/late');
  } else {
    assert.ok(stream.stats.tableUnits > prior.tableUnits);
    assert.strictEqual(before.rows[0], after.rows[0]);
  }
  finish();
}

// Fill a single alignment beyond the cache bound, then revisit the
// first key. Eviction may change identity but must preserve old snapshots.
{
  const { stream, write, finish } = start(1);
  const prior = stream.stats;
  const first = write('|**a0**|\n');
  write(Array.from({ length: 70 }, (_, i) => `|**a${String(i + 1)}**|\n`).join(''));
  const after = write('|**a0**|');
  assert.strictEqual(after.rows[0], first.rows[0]);
  assert.deepStrictEqual(after.rows.at(-1), first.rows[0]);
  assert.equal(stream.stats.lexCalls, prior.lexCalls);
  assert.equal(stream.stats.tableUnits, prior.tableUnits);
  finish();
}

console.log(
  `Lean / bundled JS / Marked agree on ${String(modeled)} prefixes of ${String(examples.length)} cell streams, ` +
    `${String(skippedProbes)} skipped probes, ${String(pendingHits)} retained pending cells and ${String(formattedHits)} formatted cache hits. ` +
    `JS / Marked also agree on ${String(prefixes - modeled)} interruption, reference and eviction prefixes.`,
);
