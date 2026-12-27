import { Marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

const stream = createIncrementalLexer();
const header = '| Place | Count |\n| :--- | ---: |\n';
const start = stream.write(header + '| River | 3 |\n');
const next = stream.write('| Hills | **5** |');
console.log('Rows:', next[0].rows.length);
console.log('Same completed row:', start[0].rows[0] === next[0].rows[0]);
console.log('Stats:', stream.stats);

const render = createIncrementalLexer();
const parser = new Marked(render.extension);
console.log(parser.parse('Seen a'));
console.log(parser.parse('Seen a **wren**'));
