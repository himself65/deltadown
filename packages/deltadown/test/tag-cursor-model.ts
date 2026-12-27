import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension, isTag, type TagToken } from 'deltadown';
import { Marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

interface Step {
  chunk: string;
  direct: boolean;
  raw: string;
  text: string;
  held: string;
  done: boolean;
  completed: string[];
}

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TagCursorVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

const settings = { tags: { stock: {}, reference: { attributes: ['url'] } } };
const reader = new Marked(createMarkdownExtension(settings));
let prefixes = 0;
let direct = 0;
let retained = 0;
for (const line of rows) {
  const { steps } = JSON.parse(line) as { steps: Step[] };
  const stream = createIncrementalLexer(settings);
  const renderer = new Marked(createIncrementalLexer(settings).extension);
  const history: [TokensList, TokensList][] = [];
  let completed: TagToken[] = [];
  let source = '';
  for (const step of steps) {
    source += step.chunk;
    const before = stream.stats;
    const actual = stream.write(step.chunk);
    const full = reader.lexer(source);
    assert.deepStrictEqual(actual, full, source);
    assert.equal(renderer.parse(source), reader.parse(source), source);
    const tags = tokenAt(actual, 0, 'paragraph').tokens.filter(isTag);
    // The cut protects tag identities. The ordinary text between tags may coalesce.
    for (const [i, prior] of completed.entries()) {
      assert.strictEqual(tags[i], prior, source);
      retained++;
    }
    completed = tags.filter((t) => t.done);
    assert.deepStrictEqual(
      completed.map((t) => t.raw),
      step.completed,
      source,
    );
    const current = tags.at(-1);
    assert.ok(current);
    assert.equal(current.raw, step.raw, source);
    assert.equal(current.text, step.text, source);
    assert.equal(current.done, step.done, source);
    if (!step.done) assert.ok(current.raw.endsWith(step.text + step.held), source);
    if (step.direct) {
      assert.equal(stream.stats.lexCalls, before.lexCalls, source);
      assert.equal(stream.stats.inlineCalls, before.inlineCalls, source);
      direct++;
    }
    history.push([actual, full]);
    prefixes++;
  }
  stream.reset();
  for (const [old, full] of history) assert.deepStrictEqual(old, full, line);
}
assert.deepStrictEqual([rows.length, prefixes, direct, retained], [48, 524, 424, 668]);
console.log(
  `Lean / JS / configured Marked agree on ${String(prefixes)} tag cursor prefixes with ${String(direct)} direct appends and ${String(retained)} retained tags.`,
);
