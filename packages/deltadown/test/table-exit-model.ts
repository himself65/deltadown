import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Input {
  prior: string[];
  initial: string;
  chunk: string;
}

interface Exit extends Input {
  raw: string;
  gap: string;
  rest: string;
  kept: number;
  rows: string[][];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TableExitVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

let exits = 0;
let prefixed = 0;
let rejected = 0;
let retained = 0;
let prefixes = 0;

for (const options of [undefined, { cjkEmphasis: true, tags: { stock: {}, reference: {} } }]) {
  const reader = options ? new Marked(createMarkdownExtension(options)) : new Marked();
  for (const newline of ['\n', '\r\n']) {
    for (const row of vectors) {
      const fixture = JSON.parse(row) as Input | Exit;
      const stream = createIncrementalLexer(options);
      const renderer = new Marked(createIncrementalLexer(options).extension);
      const history: [TokensList, TokensList][] = [];
      let source = '';
      function write(input: string) {
        const delta = input.replaceAll('\n', newline);
        source += delta;
        const actual = stream.write(delta);
        const expected = reader.lexer(source);
        assert.deepStrictEqual(actual, expected, source);
        assert.equal(renderer.parse(source), reader.parse(source), source);
        history.push([actual, expected]);
        prefixes++;
        return actual;
      }
      const offset = fixture.prior.length;
      const first = write(fixture.prior.join('') + fixture.initial);
      const kept = first.slice(0, offset);
      assert.deepStrictEqual(
        kept.map((block) => block.raw),
        fixture.prior,
      );
      const prior = tokenAt(first, offset, 'table');
      const before = stream.stats;
      const tokens = write(fixture.chunk);
      const units = stream.stats.lexUnits - before.lexUnits;
      if ('rest' in fixture) {
        const table = tokenAt(tokens, offset, 'table');
        for (const [i, token] of kept.entries()) assert.strictEqual(tokens[i], token, row);
        if (offset) prefixed++;
        assert.equal(stream.stats.lexCalls - before.lexCalls, 1, row);
        assert.equal(units, fixture.rest.length, row);
        assert.equal(table.raw, fixture.raw);
        assert.equal(tokenAt(tokens, offset + 1, 'space').raw, fixture.gap);
        assert.deepStrictEqual(tokens.slice(offset + 2), reader.lexer(fixture.rest).slice());
        assert.deepStrictEqual(
          table.rows.map((cells) => cells.map((cell) => cell.text)),
          fixture.rows,
        );
        assert.strictEqual(table.header, prior.header);
        for (let i = 0; i < fixture.kept; i++) {
          assert.strictEqual(table.rows[i], prior.rows[i]);
          retained++;
        }
        exits++;
      } else {
        // A wider pass must include more than the independent suffix.
        assert.ok(units > fixture.chunk.slice(fixture.chunk.lastIndexOf('\n\n') + 2).length, row);
        rejected++;
      }
      write('\n\nNext [link]');
      write('\n\n[link]: /later');
      stream.reset();
      for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected);
    }
  }
}
assert.deepStrictEqual(
  [vectors.length, exits, retained, rejected, prefixes, prefixed],
  [84, 208, 208, 128, 1344, 16],
);
console.log(
  `Lean / JS / Marked agree on ${String(prefixes)} table prefixes with ${String(exits)} direct exits, including ${String(prefixed)} after settled links, and ${String(rejected)} guarded exits.`,
);
