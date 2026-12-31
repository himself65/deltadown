import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  chunk: number[];
  tail: number[];
  skip: boolean;
  fields: number[][] | null;
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'PipeVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);
const decode = (units: number[]) => String.fromCharCode(...units);
const header = '|a|b|c|d|\n|:--|:--|:--|:--|\n';
let escaped = 0;
let skipped = 0;
let probes = 0;
let unicode = 0;

function replay(steps: Step[]) {
  const stream = createIncrementalLexer();
  const snapshots: { actual: TokensList; expected: TokensList }[] = [];
  let source = '';

  function write(chunk: string) {
    source += chunk;
    const actual = stream.write(chunk);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    snapshots.push({ actual, expected });
    return tokenAt(actual, 0, 'table');
  }

  write(header);
  let previousBody = '';
  for (const step of steps) {
    const prior = stream.stats;
    const table = write(decode(step.chunk));
    const tail = decode(step.tail);
    const body = source.slice(header.length).replace(/\r\n?/g, '\n');
    assert.equal(tail, body.slice(previousBody.lastIndexOf('\n') + 1));
    previousBody = body;
    const probe = `x\n:-\n${tail}`;
    const continues = Lexer.rules.block.gfm.table.exec(probe)?.[3] === tail;
    if (step.skip) {
      assert.ok(continues, source);
      assert.equal(stream.stats.tableUnits, prior.tableUnits);
      skipped++;
    } else {
      // Each negative example reaches the guard. HTML and blank lines
      // would return earlier, before the recognition probe.
      assert.equal(stream.stats.tableUnits - prior.tableUnits, probe.length);
      probes++;
      if (/[\u2028\u2029]/.test(tail)) {
        // Such a row ended the table before Marked 18.4.5, so the runtime still asks.
        assert.equal(continues, true);
        unicode++;
      }
    }
    if (continues) assert.equal(stream.stats.lexCalls, prior.lexCalls);
    else assert.ok(stream.stats.lexCalls > prior.lexCalls);

    if (step.fields) {
      assert.equal(table.rows.length, 1);
      assert.deepStrictEqual(
        table.rows[0]?.map((cell) => cell.text),
        step.fields.map(decode),
      );
      escaped++;
    }
  }
  assert.deepStrictEqual(stream.end(), marked.lexer(source));
  stream.reset();
  for (const { actual, expected } of snapshots) assert.deepStrictEqual(actual, expected);
}

const examples = vectors.trim().split('\n');
for (const line of examples) replay(JSON.parse(line) as Parameters<typeof replay>[0]);
assert.deepStrictEqual([examples.length, escaped, skipped, probes, unicode], [50, 186, 208, 20, 8]);
console.log(
  `Lean / bundled JS / Marked agree on ${String(skipped + probes)} table updates in ${String(examples.length)} streams, ` +
    `${String(escaped)} cell projections, ${String(skipped)} skipped probes, ${String(probes)} probes and ${String(unicode)} rows with Unicode separators.`,
);
