import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { Marked, marked } from 'marked';
import {
  createIncrementalLexer,
  createMarkdownExtension,
  isTag,
  type TagToken,
} from 'marked-incremental';
import { tokenAt } from './tokens.ts';

interface Example {
  chunks: string[];
  name: TagToken['name'];
  steps: Pick<TagToken, 'done' | 'text' | 'raw' | 'attributes'>[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'TagVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
  },
);
const rows = vectors.trim().split('\n');
const settings = { tags: { stock: [], reference: ['url', 'href'] } };
const reader = new Marked(createMarkdownExtension(settings));
let prefixes = 0;
for (const row of rows) {
  const { name, chunks, steps }: Example = JSON.parse(row);
  const stream = createIncrementalLexer(settings);
  const code = createIncrementalLexer(settings);
  let source = 'See ';
  stream.write(source);
  code.write('See <code>');
  for (const [i, chunk] of chunks.entries()) {
    source += chunk;
    const current = stream.write(chunk);
    // Outside the model, the same opening must stay literal in a raw job.
    assert.deepStrictEqual(code.write(chunk), marked.lexer(source.replace('See ', 'See <code>')));
    assert.deepStrictEqual(current, reader.lexer(source), source);
    const tag = tokenAt(current, 0, 'paragraph').tokens[1];
    assert.ok(tag && isTag(tag), source);
    assert.deepStrictEqual(tag, { type: 'tag', name, ...steps[i] }, source);
    prefixes++;
  }
}
assert.equal(rows.length, 43);
assert.equal(prefixes, 184);
console.log(`Lean / bundled JS / configured Marked agree on ${prefixes} literal tag prefixes.`);
