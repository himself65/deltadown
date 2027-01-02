// The Lean model of Marked changes the case of a label as the JavaScript engine does. Each character
// that has a case is in some of these labels, and each that counts for the sigma at the end of a word.
//
// Usage: node test/label-case-model.ts [seed] [random labels per group]
import assert from 'node:assert/strict';
import { marked } from 'marked';
import { ask } from './lean.ts';
import { tables } from './unicode.ts';

const [seed = 1, count = 400] = process.argv.slice(2).map(Number);
let state = seed;
function random(limit: number): number {
  state = (Math.imul(state, 1_664_525) + 1_013_904_223) >>> 0;
  return Math.floor((state / 2 ** 32) * limit);
}

const characters: string[] = [];
for (let c = 0; c <= 0x10ffff; c++) {
  const text = String.fromCodePoint(c);
  const changes = text.toLowerCase() !== text || text.toUpperCase() !== text;
  if (changes || /[\p{Cased}\p{Case_Ignorable}]/u.test(text)) characters.push(text);
}

// Lean has no half of a surrogate pair in its strings, so both sides write another character.
const encode = (text: string) =>
  text.replace(/[\ud800-\udfff]/g, (unit) => String.fromCodePoint(0x100000 + unit.charCodeAt(0)));

/** Labels with this character. The Greek letter is a sigma, and the `ı` has no dot. */
const around = (c: string) => [
  ...[`x${c}y`, `${c}Σ`, `a${c}Σ`, `aΣ${c}`, `aΣ${c}b`, `Σ${c}Σ${c}`, `ı${c}ı`],
];
const other = ['Σ', 'Σ', 'σ', 'ς', 'a', 'B', "'", ' ', 'ı', '1', '.', '\ud801', '\udc00'];

let links = 0;
/** Each label is defined, and below this the document has it in upper and in lower case. */
async function compare(group: string[]): Promise<void> {
  const labels = group.flatMap(around);
  for (let i = 0; i < count; i++) {
    const parts = Array.from({ length: 1 + random(7) }, () =>
      random(3) ? group[random(group.length)] : other[random(other.length)],
    );
    labels.push(parts.join(''));
  }
  const documents = labels
    .filter((label) => label.trim())
    .map((label) => `[${label}]: /u\n\n[${label.toUpperCase()}] [${label.toLowerCase()}]`);
  const lines = await ask('MarkedVectors', [
    tables(documents),
    ...documents.map((source) => [20000, encode(source)]),
  ]);
  assert.equal(lines.length, documents.length);
  for (const [i, source] of documents.entries()) {
    const [, definitions, html] = JSON.parse(lines[i] ?? '') as [
      tokens: unknown,
      definitions: [label: string, href: string, title: string | null][],
      html: string,
    ];
    const keys = Object.keys(marked.lexer(source).links);
    const name = JSON.stringify(source);
    assert.deepStrictEqual(
      definitions.map(([label]) => label),
      keys.map(encode),
      name,
    );
    const expected = marked.parse(source, { async: false });
    assert.equal(html, encode(expected), name);
    links += expected.split('<a ').length - 1;
  }
}

// The model looks for a character in lists, so short ones are faster.
const size = 400;
const groups = Array.from({ length: Math.ceil(characters.length / size) }, (_, i) =>
  characters.slice(i * size, (i + 1) * size),
);
for (const group of groups) await compare(group);
console.log(
  `The Lean model of Marked changes the case of labels with ${String(characters.length)} ` +
    `characters like the JavaScript engine, and it finds the same ${String(links)} links.`,
);
