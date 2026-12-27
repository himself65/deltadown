// What the libraries draw. Everything here is made up.

const repeat = (count, line) => Array.from({ length: count }, (_, i) => line(i + 1)).join('\n');
const states = ['done', 'waiting', 'running', 'failed'];

/** One answer with every common kind of block. */
export const answer = `## How a request reaches the server

When you open a page, the browser first needs the address of the server. It asks a **DNS resolver**,
which often has the answer from an earlier question. Then it opens a connection, agrees on keys with
*TLS*, and sends the request. Each step costs at least one round trip, so distance matters more than
bandwidth for the first byte.

1. **Look up the name.** The answer is kept for as long as its \`TTL\` says.
2. **Open a connection.** With [HTTP/3](https://en.wikipedia.org/wiki/HTTP/3) this and the keys take one round trip.
3. **Send the request.** The server starts to answer before it has the whole page.

### What each step costs

| Step | Near | Far | What helps |
| --- | ---: | ---: | --- |
| DNS | 2 ms | 40 ms | A resolver close to the reader |
| Connect | 5 ms | 150 ms | \`HTTP/3\`, or a connection that is still open |
| TLS | 5 ms | 150 ms | Resuming an earlier session |
| First byte | 20 ms | 180 ms | **Streaming** the page |

A small client shows the parts as they arrive:

\`\`\`ts
const response = await fetch('/answer');
const reader = response.body.pipeThrough(new TextDecoderStream()).getReader();
let text = '';
for (;;) {
  const { done, value } = await reader.read();
  if (done) break;
  text += value;
  show(text);
}
\`\`\`

> **Tip:** measure from where your readers are. A server in the next room hides every one of these
> costs.

- Keep connections open, and reuse them.
  - One connection for all requests is enough with \`HTTP/2\`.
  - Close it when the page is hidden for long.
- Send the first part of the page *before* the slow query.
- Do not wait for fonts: show the text with what is there.

`;

export const texts = {
  answer: { label: 'An answer', text: answer.repeat(4).trimEnd() },
  table: {
    label: 'A table of 100 rows',
    text: `| # | Task | State | Time | Note |\n| ---: | --- | --- | ---: | --- |\n${repeat(
      100,
      (i) =>
        `| ${i} | \`task-${i}\` | **${states[i % 4]}** | ${(i * 37) % 900} ms | Reads [entry ${i}](https://example.com/${i}) first |`,
    )}`,
  },
  list: {
    label: 'A list of 100 items',
    text: repeat(100, (i) => `- **Step ${i}.** Read the \`config\` file and check that *every* key has a value.`),
  },
  code: {
    label: 'A code block of 200 lines',
    text: `\`\`\`ts\n${repeat(200, (i) => `const total${i} = add(items[${i}].price, items[${i}].tax); // ${i}`)}\n\`\`\``,
  },
  paragraph: {
    label: 'A paragraph of 1,500 characters',
    text: `${Array.from({ length: 15 }, (_, i) => `The ${i + 1}. sentence has a **bold** word, some \`code\` and [a link](https://example.com/${i}), then it ends.`).join(' ')}`,
  },
};
