import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer } from 'deltadown';
import { Marked, marked } from 'marked';

interface Example {
  prior: number[];
  chunk: number[];
  stable: number[][];
  window: number[];
  offsets: number[];
  first: number | null;
  absent: boolean[];
  closed: boolean;
  previous: boolean;
  detect: boolean;
  whole: boolean;
}

const decode = (units: number[]) => String.fromCharCode(...units);
const normalize = (text: string) => text.replace(/\r\n?/g, '\n');

const lines = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'MarkerPrefixVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

let skippedDestination = 0;
let skippedAbsent = 0;
let skippedClosed = 0;
let split = 0;
let splitCRLF = 0;
let recovered = 0;
let whole = 0;

for (const line of lines) {
  const row = JSON.parse(line) as Example;
  const before = decode(row.prior);
  const chunk = decode(row.chunk);
  const source = before + chunk;
  const normalized = normalize(source);
  const stable = row.stable.map(decode);
  assert.equal(stable.join('') + decode(row.window), normalized);
  assert.equal(normalized.indexOf('['), row.first ?? -1);
  assert.deepStrictEqual(
    Array.from(normalized.matchAll(/\]:/g), (m) => m.index),
    row.offsets,
  );
  assert.deepStrictEqual(
    row.offsets.map((i) => !normalized.slice(0, i).includes('[')),
    row.absent,
  );
  if (before.endsWith(']') && chunk.startsWith(':')) {
    assert.equal(row.offsets[0], normalize(before).length - 1);
    split++;
  }
  if (before.endsWith('\r') && chunk.startsWith('\n')) splitCRLF++;

  const stream = createIncrementalLexer();
  const parser = new Marked(createIncrementalLexer().extension);
  const initial = stream.write(before);
  const saved = marked.lexer(before);
  assert.deepStrictEqual(initial, saved, before);
  assert.equal(parser.parse(before), marked.parse(before), before);
  assert.deepStrictEqual(
    initial.slice(0, stable.length).map((block) => block.raw),
    stable,
    before,
  );

  const prior = stream.stats;
  assert.equal(prior.fallback, 0, before);
  const written = stream.write(chunk);
  assert.deepStrictEqual(written, marked.lexer(source), source);
  assert.equal(parser.parse(source), marked.parse(source), source);
  assert.equal(stream.stats.fallback, Number(row.detect), source);
  if (row.detect) {
    assert.equal(stream.stats.full - prior.full, Number(row.whole), source);
    assert.equal(stream.stats.rebindings - prior.rebindings, Number(!row.whole), source);
    recovered++;
    if (row.whole) whole++;
  } else {
    assert.deepStrictEqual(written.links, initial.links);
    for (let i = 0; i < stable.length; i++) assert.strictEqual(written[i], initial[i]);
    if (row.previous) {
      if (row.absent[0]) skippedAbsent++;
      else if (row.closed) skippedClosed++;
      else {
        const at = row.offsets[0];
        assert.ok(at !== undefined);
        assert.match(normalized.slice(at + 2, at + 2 + 128), /^ *[^<\s]\S* +[a-zA-Z]/);
        skippedDestination++;
      }
    }
  }
  assert.strictEqual(stream.end(), written);
  assert.deepStrictEqual(initial, saved, source);
}
assert.equal(lines.length, 440);
assert.equal(split, 210);
assert.equal(splitCRLF, 10);
assert.equal(recovered, 250);
assert.equal(whole, 196);
assert.equal(skippedAbsent, 40);
assert.equal(skippedClosed, 60);
assert.equal(skippedDestination, 30);
console.log(
  `Lean / bundled JS / Marked agree on ${String(lines.length * 2)} marker-prefix writes, ${String(split)} split markers and ${String(splitCRLF)} split CRLFs. Skipped ${String(skippedAbsent)} recoveries without an opener, ${String(skippedClosed)} after a closed label and ${String(skippedDestination)} with impossible destinations.`,
);
