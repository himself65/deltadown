import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createIncrementalLexer, createMarkdownExtension } from 'deltadown';
import { Lexer, Marked, type TokensList } from 'marked';
import { tokenAt } from './tokens.ts';

// The law in Edits.Laws: the spans before a closed tag do not depend on its body.
const settings = { tags: { ref: { attributes: ['url', 'n'] }, 'note-x': {} } };
const reader = new Marked(createMarkdownExtension(settings));
// With any inline extension Marked reads `_a@b.c` as one address, and without one it does not.
const inert = new Marked({
  extensions: [{ name: 'inert', level: 'inline', tokenizer: () => undefined, renderer: () => '' }],
});

let state = 20_261_229;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}
function pick(pieces: readonly string[]): string {
  return pieces[random(pieces.length)] ?? '';
}
const join = (pieces: readonly string[], limit: number) =>
  Array.from({ length: random(limit + 1) }, () => pick(pieces)).join('');

const prose = [
  ...['a', 'b ', ' ', '猫', '*', '**', '_', '__', '`', '``', '~~', '~', '1', '.', '1. ', '- '],
  ...[
    '\\',
    '\\*',
    '&amp;',
    '&',
    'http://x.y',
    'www.x.y',
    'a@b.c',
    '(',
    ')',
    '|',
    '!',
    '#',
    '"',
    "'",
  ],
  ...['*s*', '**s**', '`c`', '=', ':', '[', ']', '<', '\n', '    '],
];
const attributes = [
  ...[
    ' url="x"',
    " url='y'",
    ' n=1',
    ' url',
    '  n="a b"',
    ' url="*"',
    ' n=_',
    ' q="|"',
    ' url="a/b"',
  ],
  ...[' ', ' n=', '"', '/', ' url="`"', ' n=a/', ' N="1"', " n='\"'", ' 1', '='],
];
const inside = [
  ...[
    'a',
    ' ',
    '猫',
    '*',
    '**',
    '_',
    '__',
    '~~',
    '&amp;',
    '(',
    ')',
    '"',
    "'",
    '#',
    '- ',
    '1. ',
    '>',
  ],
  ...[
    'http://x.y',
    'a@b.c',
    '!',
    '=',
    '\\',
    '`',
    '[',
    ']',
    '|',
    '<',
    '\n',
    'miq',
    '/',
    '</re',
    '\t',
  ],
];

interface Edit {
  lead: string;
  opening: string;
  close: string;
  bodies: string[];
}
const edits: Edit[] = Array.from({ length: 60_000 }, () => {
  const name = pick(['ref', 'ref', 'note-x', 'other']);
  return {
    lead: random(4) ? pick(['a', 'See ', '猫 ']) + join(prose, 5) : join(prose, 5),
    opening: `<${name}${join(attributes, 2)}>`,
    close: `</${random(20) ? name : 'ref'}>`,
    bodies: ['', ...Array.from({ length: 5 }, () => join(inside, 4))],
  };
});

const rows = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'EditVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    input: edits.map((e) => JSON.stringify([e.lead, [e.opening, [e.close, e.bodies]]])).join('\n'),
    maxBuffer: 64 * 1024 * 1024,
  },
)
  .trim()
  .split('\n');
assert.equal(rows.length, edits.length);

/** Only the closed tag at the end of the paragraph is new. */
function edited(before: TokensList, after: TokensList): boolean {
  const [old, paragraph] = [before[0], after[0]];
  if (old?.type !== 'paragraph' || paragraph?.type !== 'paragraph') return false;
  const [prior, tokens] = [old.tokens ?? [], paragraph.tokens ?? []];
  const last = tokens.length - 1;
  return (
    before.length === 1 &&
    after.length === 1 &&
    prior.length === tokens.length &&
    prior[last]?.type === 'tag' &&
    tokens[last]?.type === 'tag' &&
    last > 0 &&
    tokens[last] !== prior[last] &&
    tokens.slice(0, -1).every((token, at) => token === prior[at])
  );
}

const counts = { tagged: 0, bodies: 0, fast: 0 };
for (const [i, { lead, opening, close, bodies }] of edits.entries()) {
  const [tagged, literal] = JSON.parse(rows[i] ?? '') as [boolean, boolean[]];
  if (tagged) {
    counts.tagged++;
    // The marker stands for the whole tag, so the body cannot have any effect.
    const spans = new Lexer(inert.defaults).inlineTokens(`${lead}<miq0>`);
    assert.equal(tokenAt(spans, -1, 'html').raw, '<miq0>', JSON.stringify(lead));
    for (const [j, body] of bodies.entries()) {
      if (!literal[j]) continue;
      const raw = lead + opening + body + close;
      const actual = reader.lexer(raw);
      assert.equal(actual.length, 1, JSON.stringify(raw));
      assert.equal(Object.keys(actual.links).length, 0);
      const paragraph = tokenAt(actual, 0, 'paragraph');
      const tag = paragraph.tokens.at(-1);
      assert.deepStrictEqual(
        paragraph,
        { type: 'paragraph', raw, text: raw, tokens: [...spans.slice(0, -1), tag] },
        JSON.stringify(raw),
      );
      assert.equal(tag?.type, 'tag');
      assert.equal(tag.raw, opening + body + close);
      assert.equal('text' in tag && tag.text, body);
      assert.equal('done' in tag && tag.done, true);
      counts.bodies++;
    }
  }
  // Wherever the bundled lexer changes only the tag, the premises hold.
  const stream = createIncrementalLexer(settings);
  let old = 0;
  let previous = stream.write(lead + opening + (bodies[0] ?? '') + close);
  for (const [j, body] of bodies.entries()) {
    if (!j) continue;
    const source = lead + opening + body + close;
    const before = previous;
    previous = stream.update(source);
    assert.deepStrictEqual(previous, reader.lexer(source), JSON.stringify(source));
    if (body !== bodies[old] && edited(before, previous)) {
      assert.ok(tagged && literal[j] && literal[old], JSON.stringify(source));
      counts.fast++;
    }
    old = j;
  }
}
assert.deepStrictEqual(counts, { tagged: 25_465, bodies: 98_561, fast: 18_345 });
console.log(
  'Marked reads 98561 bodies in 25465 closed tags as the model says, and the premises hold in all 18345 edits of the bundled JS.',
);
