// What the result of each parser says about two parts of the grammar that depend on text elsewhere: a
// link whose address comes later, and the alignment of a column. Two texts differ only in that part.
// If the results are the same, the parser leaves the part to the application.
//
//   node grammar.mjs
import { writeFileSync } from 'node:fs';
import { parsers } from './parsers.mjs';

const pairs = {
  // The second text defines another label. Labels are the same again before the comparison.
  definitions: ['See [docs][d] now.\n\n[d]: https://example.com/\n', 'See [docs][d] now.\n\n[q]: https://example.com/\n'],
  alignment: ['| a | b |\n| --- | ---: |\n| 1 | 2 |\n', '| a | b |\n| --- | ---- |\n| 1 | 2 |\n'],
};
// These repeat the source and say nothing about its meaning.
const source = new Set(['raw', 'position', 'content', 'map', 'id']);
const plain = (key, value) => (source.has(key) ? undefined : value);

const results = {};
for (const [name, { load, same }] of Object.entries(parsers)) {
  const start = await load();
  const read = (text) => {
    const result = start()(text, text);
    const shown = name === '@lezer/markdown' ? same(result) : JSON.stringify(result, plain);
    return shown.replaceAll(/\bq\b/g, 'd');
  };
  results[name] = Object.fromEntries(Object.entries(pairs).map(([part, [a, b]]) => [part, read(a) !== read(b)]));
}
console.table(results);
writeFileSync(`${import.meta.dirname}/results/grammar.json`, `${JSON.stringify(results, null, 2)}\n`);
