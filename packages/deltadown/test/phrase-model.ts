import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Marked, marked } from 'marked';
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

interface Preview {
  preview: NonNullable<PhraseVector['spans']>[number];
  close: number[];
}

function checkPreview({ preview, close }: Preview) {
  const source = decode(preview.raw);
  const stream = createIncrementalLexer();
  const prior = stream.write(source);
  const expected = marked.lexer(source);
  assert.deepStrictEqual(prior, expected, source);
  assert.deepStrictEqual(tokenAt(prior, 0, 'paragraph').tokens, [
    { type: preview.type, raw: source, text: decode(preview.text), escaped: false },
  ]);
  assert.equal(stream.stats.lexCalls + stream.stats.inlineCalls, 0, source);
  const suffix = decode(close);
  assert.deepStrictEqual(stream.write(suffix), marked.lexer(source + suffix), source);
  assert.deepStrictEqual(prior, expected, source);
}

interface CjkPartial {
  cjkPartial: NonNullable<PhraseVector['spans']>;
  left: number[];
  body: number[];
}

function checkPartial({ cjkPartial, left, body }: CjkPartial) {
  const options = { cjkEmphasis: true };
  const stream = createIncrementalLexer(options);
  const full = new Marked(createMarkdownExtension(options));
  const start = '**开头**' + decode(left);
  const tail = '**' + decode(body) + '*';
  const first = stream.write(start);
  const prior = stream.write(tail);
  const source = start + tail;
  const expected = full.lexer(source);
  assert.deepStrictEqual(prior, expected, source);
  assert.deepStrictEqual(
    tokenAt(prior, 0, 'paragraph')
      .tokens.slice(1)
      .map((t) => ({
        type: t.type,
        raw: t.raw,
        text: 'text' in t ? (t.text as unknown) : undefined,
      })),
    cjkPartial.map(({ type, raw, text }) => ({ type, raw: decode(raw), text: decode(text) })),
    source,
  );
  assert.equal(stream.stats.inlineCalls, 0, source);
  assert.deepStrictEqual(stream.write('*'), full.lexer(source + '*'), source);
  assert.deepStrictEqual(first, full.lexer(start), start);
  assert.deepStrictEqual(prior, expected, source);
}

let partials = 0;
let previews = 0;
const rows = vectors.trim().split('\n');
for (const row of rows) {
  const vector = JSON.parse(row) as PhraseVector | Preview | CjkPartial;
  if ('cjkPartial' in vector) {
    checkPartial(vector);
    partials++;
  } else if ('preview' in vector) {
    checkPreview(vector);
    previews++;
  } else replay(vector);
}
assert.equal(previews, 120);
assert.equal(partials, 24);
assert.equal(rows.length - previews - partials, 142);
assert.equal(accepted, 124);
console.log(
  `Lean / bundled JS / Marked agree on ${String(partials)} CJK closers, ${String(previews)} provisional phrases and ${String(rows.length - previews - partials)} phrase cases (${String(accepted)} accepted), ${String(prefixes)} prefixes of ${String(streams)} streams.`,
);
