import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
import { tokenAt } from './tokens.ts';

interface PhraseVector {
  input: number[];
  spans: { type: string; raw: number[]; text: number[]; href: number[] | null }[] | null;
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'PhraseVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
);
const decode = (units: number[]) => String.fromCharCode(...units);
let accepted = 0;
let streams = 0;
let prefixes = 0;

function replay({ input, spans }: PhraseVector) {
  const source = decode(input);
  const expected = marked.lexer(source);
  const stream = createIncrementalLexer();
  const direct = stream.write(source);
  assert.deepStrictEqual(direct, expected, source);
  streams++;
  prefixes++;
  if (spans) {
    accepted++;
    assert.equal(stream.stats.lexCalls + stream.stats.inlineCalls, 0, source);
    const { tokens } = tokenAt(direct, 0, 'paragraph');
    assert.deepStrictEqual(
      tokens.map((t) => ({
        type: t.type,
        raw: t.raw,
        text: 'text' in t ? (t.text as unknown) : undefined,
        href: t.type === 'link' ? (t.href as unknown) : null,
      })),
      spans.map(({ type, raw, text, href }) => ({
        type,
        raw: decode(raw),
        text: decode(text),
        href: href && decode(href),
      })),
      source,
    );
  }
  // A provisional delimiter, unfinished link or rejected grammar can
  // use the reference at any cut. Each old snapshot must survive completion.
  for (let cut = 1; cut < source.length; cut++) {
    stream.reset();
    const first = source.slice(0, cut);
    const prior = stream.write(first);
    const reference = marked.lexer(first);
    assert.deepStrictEqual(prior, reference, first);
    assert.deepStrictEqual(stream.write(source.slice(cut)), expected, source);
    assert.deepStrictEqual(prior, reference, first);
    streams++;
    prefixes += 2;
  }
  assert.deepStrictEqual(direct, expected, source);
}

const rows = vectors.trim().split('\n');
for (const row of rows) replay(JSON.parse(row) as Parameters<typeof replay>[0]);
assert.equal(rows.length, 142);
assert.equal(accepted, 124);
console.log(
  `Lean / bundled JS / Marked agree on ${String(rows.length)} phrase cases (${String(accepted)} accepted), ${String(prefixes)} prefixes of ${String(streams)} streams.`,
);
