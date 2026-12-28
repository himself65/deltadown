// Copies the texts and results of bench/website into data/, with fewer points per line.
//
//   node scripts/data.mjs [folder with the results]
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const root = join(import.meta.dirname, '..');
const from = process.argv[2] ?? join(root, '../../bench/website/results');
const read = (name) => JSON.parse(readFileSync(join(from, `${name}.json`), 'utf8'));
const write = (name, data) =>
  writeFileSync(join(root, 'data', `${name}.json`), `${JSON.stringify(data)}\n`);

const median = (values) => values.toSorted((a, b) => a - b)[values.length >> 1];

/** The medians of up to 80 equal parts. */
function line(times) {
  const length = Math.min(80, times.length);
  const at = (i) => Math.floor((i * times.length) / length);
  return Array.from({ length }, (_, i) => median(times.slice(at(i), at(i + 1))));
}

const { about, results } = read('react');
write('react', { about, results: results.map(({ times, ...result }) => ({ ...result, line: line(times) })) });
for (const name of ['colors', 'engines', 'grammar', 'memory', 'parser-memory', 'parsers', 'peak', 'stays', 'story']) write(name, read(name));

const { texts } = await import(pathToFileURL(join(from, '../texts.mjs')).href);
write('texts', Object.fromEntries(Object.entries(texts).map(([name, { text }]) => [name, text])));

const { plan } = await import(pathToFileURL(join(from, '../plan.mjs')).href);
write('plan', { en: plan('en'), zh: plan('zh') });
