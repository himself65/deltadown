// What `speed.mjs` measures. It runs once for each version, in a process of its own.
import { createIncrementalLexer } from 'the-lexer';
import { createView } from 'the-view';

const many = (n, line) => Array.from({ length: n }, (_, i) => line(i + 1)).join('\n');
const table = `| # | Task | State | Note |\n| ---: | --- | --- | --- |\n${many(
  60,
  (i) => `| ${i} | \`task-${i}\` | **done** | Reads [entry ${i}](https://example.com/${i}) first |`,
)}`;
const list = many(60, (i) => `- **Step ${i}.** Read the \`config\` file, and *every* key has a value.`);
const code = `\`\`\`ts\n${many(100, (i) => `const total${i} = add(items[${i}].price); // ${i}`)}\n\`\`\``;
const english = many(
  12,
  (i) => `The ${i}. sentence has a **bold** word, some \`code\` and [a link](https://example.com/${i}).`,
);
const chinese =
  '预期**改善**，但 follow-up 仍需确认。数据约为 5%，详见 https://example.org。'.repeat(12);
const answer = ['## Summary', english, list, '### 比较', table, chinese, code].join('\n\n');
const texts = { answer, table, list, code, english, chinese };

const plain = {};
const cjk = { cjkEmphasis: true, singleTilde: false, cjkUrlBoundary: true, tags: { stock: {} } };
const step = 24;
let used = 0;

const lexer = (options) => (text) => {
  const stream = createIncrementalLexer(options);
  for (let i = 0; i < text.length; i += step) used += stream.write(text.slice(i, i + step)).length;
};
const view = (options) => (text) => {
  const stream = createView({ options });
  for (let i = step; i < text.length; i += step) used += stream.update(text.slice(0, i)).length;
  used += stream.update(text, false).length;
};

const result = {};
for (const [kind, run] of Object.entries({
  lexer: lexer(plain),
  'lexer, CJK options': lexer(cjk),
  view: view(plain),
  'view, CJK options': view(cjk),
})) {
  for (const [name, text] of Object.entries(texts)) {
    const times = [];
    // The first part of the time only warms up the code.
    const begin = performance.now();
    for (let now = begin; now < begin + 160 || !times.length; ) {
      run(text);
      const end = performance.now();
      if (now > begin + 60) times.push(end - now);
      now = end;
    }
    result[`${kind}: ${name}`] = times.sort((a, b) => a - b)[times.length >> 1];
  }
}
if (!used) throw new Error('no output');
console.log(JSON.stringify(result));
