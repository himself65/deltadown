import { Marked, type Token, type Tokens } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

const stream = createIncrementalLexer();
const header = '| Place | Count |\n| :--- | ---: |\n';
const start = stream.write(`${header}| River | 3 |\n`);
const next = stream.write('| Hills | **5** |');

const isTable = (token: Token): token is Tokens.Table => token.type === 'table';
const before = start.find(isTable);
const after = next.find(isTable);
if (before && after) {
  console.log('Rows:', after.rows.length);
  console.log('Same completed row:', before.rows[0] === after.rows[0]);
}
console.log('Stats:', stream.stats);

// A separate stream can use Marked's parse() with complete source prefixes.
const render = createIncrementalLexer();
const parser = new Marked(render.extension);
console.log(parser.parse('Seen a'));
console.log(parser.parse('Seen a **wren**'));
