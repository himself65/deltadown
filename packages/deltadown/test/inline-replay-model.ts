import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension, isPendingTag } from 'deltadown';
import { Marked, type Token } from 'marked';
import { tokenAt } from './tokens.ts';

interface Window {
  src: number[];
  cuts: number[];
}

interface Replay extends Window {
  chunk: number[];
  tags: boolean;
  sameText: boolean | null;
  output: { kind: string; raw: number[]; text?: number[]; escaped?: boolean }[] | null;
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'InlineReplayVectors.lean'],
  { cwd: new URL('../proofs/', import.meta.url), encoding: 'utf8' },
)
  .trim()
  .split('\n');

const decode = (units: number[]) => String.fromCharCode(...units);
const encode = (text: string) => Array.from({ length: text.length }, (_, i) => text.charCodeAt(i));

// Independent reference for the former per-candidate sliced expression.
// Keep the non-Unicode semantics even on an unpaired surrogate.
const pair = /^(?:[ \n]\S|[，。、：；！？（）《》“”](?![\ufe00-\ufe0fwW])[^\s\\\x60[*_~<])/;
function sliced(source: string, limit: number) {
  for (let i = Math.min(source.length - 1, limit); i > 0; i--) {
    if (pair.test(source.slice(i - 1, i + 1))) return i;
  }
  return 0;
}

function project(span: Token) {
  const raw = encode(span.raw);
  if (isPendingTag(span)) return { kind: 'pending', raw };
  if (span.type !== 'text') return { kind: span.type, raw };
  const text = tokenAt([span], 0, 'text');
  return { kind: 'text', raw, text: encode(text.text), escaped: text.escaped };
}

const config = {
  cjkEmphasis: true,
  singleTilde: false,
  cjkUrlBoundary: true,
  tags: { stock: {}, reference: {} },
};
const readers = [new Marked(), new Marked(createMarkdownExtension(config))];
let cuts = 0;
let checks = 0;
let declines = 0;
let literal = 0;
let decoded = 0;
for (const line of vectors) {
  const example = JSON.parse(line) as Window | Replay;
  const raw = decode(example.src);
  for (const [limit, expected] of example.cuts.entries()) {
    assert.equal(sliced(raw, limit), expected, line);
    cuts++;
  }
  if (!('chunk' in example)) continue;
  for (const [index, reader] of readers.entries()) {
    if (index === 0 && example.tags) continue;
    const stream = createIncrementalLexer(index === 0 ? undefined : config);
    const source = '**Hold**' + raw;
    const initial = stream.write(source);
    const original = reader.lexer(source);
    assert.deepStrictEqual(initial, original, line);
    const prior = tokenAt(initial, 0, 'paragraph').tokens;
    const before = stream.stats;
    const chunk = decode(example.chunk);
    const snapshot = stream.write(chunk);
    assert.deepStrictEqual(snapshot, reader.lexer(source + chunk), line);
    const current = tokenAt(snapshot, 0, 'paragraph').tokens;
    if (example.output) {
      assert.deepStrictEqual(current.map(project), example.output, line);
      assert.strictEqual(current[0], prior[0], line);
      assert.equal(stream.stats.lexCalls, before.lexCalls, line);
      if (example.sameText !== null) {
        // The settled head after **Hold** is literal. Only the first suffix
        // run can make the merged text differ from its raw spelling.
        const merged = tokenAt(current, 1, 'text');
        assert.equal(merged.text === merged.raw, example.sameText, line);
        if (example.sameText) literal++;
        else decoded++;
      }
      if (!example.tags) {
        // The detected cut is observable through the size of the inline job.
        const at = sliced(raw, raw.length);
        assert.equal(stream.stats.inlineCalls - before.inlineCalls, 1, line);
        assert.equal(
          stream.stats.inlineUnits - before.inlineUnits,
          raw.length - at + chunk.length,
          line,
        );
      }
    } else {
      assert.notStrictEqual(current[0], prior[0], line);
      declines++;
    }
    assert.deepStrictEqual(initial, original, line);
    checks++;
  }
}
assert.deepStrictEqual([vectors.length, cuts, checks, declines], [385, 4102, 354, 2]);
assert.deepStrictEqual([literal, decoded], [345, 2]);
console.log(
  `Lean / JS agree on ${String(cuts)} sliced word cuts and ${String(checks)} bundled Marked replays, including ${String(literal)} literal merges, ${String(decoded)} decoded merges and ${String(declines)} entity conflicts.`,
);
