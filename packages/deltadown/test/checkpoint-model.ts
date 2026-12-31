import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
import { tokenAt } from './tokens.ts';

type Example =
  | { kind: 'inline'; raw: string; safe: boolean; anchor: boolean }
  | { kind: 'definition'; rest: string; safe: boolean; titleStart: boolean; closing: string };

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'CheckpointVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);

function replay(example: Example, newline: string) {
  const stream = createIncrementalLexer();
  let source = '';
  function write(chunk: string) {
    const text = chunk.replaceAll('\n', newline);
    source += text;
    const actual = stream.write(text);
    const expected = marked.lexer(source);
    assert.deepStrictEqual(actual, expected, source);
    return { actual, expected };
  }

  const first = write(
    example.kind === 'inline' ? `${example.raw}\n\nNext` : `[x]: /x\n${example.rest}\n\nMore`,
  );
  const prior = stream.stats;
  const second = write(example.kind === 'inline' ? ' www.example.com' : example.closing);
  // Anchor's queue check also accepts non-anchor tags such as <abbr>.
  const stable = example.kind === 'inline' ? !example.anchor : example.safe;
  assert.equal(stream.stats.full - prior.full, Number(!stable), source);
  if (stable) assert.strictEqual(first.actual[0], second.actual[0]);
  if (example.kind === 'inline') {
    const paragraph = tokenAt(second.actual, 2, 'paragraph');
    // Marked 18.4.5 starts every block outside a link. The stream reads the anchor again
    // anyway, because an older version does not.
    assert.ok(
      paragraph.tokens.some((token) => token.type === 'link'),
      source,
    );
    write('\n\nAfter <img> www.example.org');
  } else {
    assert.equal(example.titleStart, !example.safe);
    assert.equal(stream.stats.fallback - prior.fallback, Number(example.titleStart), source);
    if (example.safe) {
      assert.strictEqual(first.actual[1], second.actual[1]);
      assert.equal(second.actual.links.y?.href, '/y');
    }
    write(' [x] [y]');
  }
  assert.deepStrictEqual(first.actual, first.expected);
  assert.deepStrictEqual(second.actual, second.expected);
}

const examples = vectors.trim().split('\n');
for (const line of examples) {
  const example = JSON.parse(line) as Example;
  replay(example, '\n');
  replay(example, '\r\n');
}
assert.equal(examples.length, 19);
console.log('Lean / bundled JS / Marked agree on 114 prefixes of 38 HTML and definition streams.');
