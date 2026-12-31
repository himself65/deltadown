import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Lexer, Marked, marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  chunk: number[];
  tail: number[];
  skip: boolean;
  fields: number[][] | null;
}

interface Preview {
  provisional: { chunk: number[]; line: number[] | null }[];
  table: boolean;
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

const counts = { lines: 0, rejected: 0, tables: 0 };
const configured = { cjkEmphasis: true, cjkUrlBoundary: true, tags: { stock: {} } };
function preview({ provisional, table }: Preview) {
  for (const options of [undefined, configured]) {
    const reader = options ? new Marked(createMarkdownExtension(options)) : new Marked();
    for (const method of ['write', 'update'] as const) {
      const stream = createIncrementalLexer(options);
      const history: [TokensList, TokensList][] = [];
      let source = '';
      for (const step of provisional) {
        const chunk = decode(step.chunk);
        source += chunk;
        const previous = stream.stats;
        const actual = method === 'write' ? stream.write(chunk) : stream.update(source);
        const expected = reader.lexer(source);
        assert.deepStrictEqual(actual, expected, source);
        history.push([actual, expected]);
        if (step.line !== null) {
          const raw = decode(step.line);
          const text = { type: 'text', raw, text: raw, escaped: false };
          assert.deepStrictEqual(
            [...actual],
            [{ type: 'paragraph', raw, text: raw, tokens: [text] }],
          );
          assert.equal(Object.keys(actual.links).length, 0);
          assert.equal(stream.stats.lexCalls, previous.lexCalls, source);
          counts.lines++;
        } else {
          // A delimiter needs the complete header again, even after an isolated CR.
          assert.ok(stream.stats.lexCalls > previous.lexCalls, source);
          counts.rejected++;
        }
      }
      assert.equal(stream.end()[0]?.type === 'table', table, source);
      if (table) counts.tables++;
      stream.reset();
      for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
    }
  }
}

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

let rows = 0;
let previews = 0;
for (const line of vectors.trim().split('\n')) {
  const example = JSON.parse(line) as Step[] | Preview;
  if (Array.isArray(example)) {
    replay(example);
    rows++;
  } else {
    preview(example);
    previews++;
  }
}
assert.deepStrictEqual([rows, escaped, skipped, probes, unicode], [50, 186, 208, 20, 8]);
assert.equal(previews, 24);
assert.deepStrictEqual(counts, { lines: 148, rejected: 108, tables: 28 });
console.log(
  `Lean / bundled JS / Marked agree on ${String(counts.lines)} provisional lines, ${String(counts.rejected)} rejections, ` +
    `${String(counts.tables)} table transitions and ${String(skipped + probes)} table updates in ${String(rows)} streams, ` +
    `${String(escaped)} cell projections, ${String(skipped)} skipped probes, ${String(probes)} probes and ${String(unicode)} rows with Unicode separators.`,
);
