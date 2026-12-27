import fs from 'node:fs';
const corpus = JSON.parse(fs.readFileSync('streams.json'));
export const options = corpus.options;
function sequences({ name, edits }) {
  let s = '';
  const seq = edits.map(([back, append]) => (s = s.slice(0, s.length - back) + append));
  return { name, seq };
}
export const decks = { raw: corpus.raw.map(sequences), web: corpus.web.map(sequences) };
