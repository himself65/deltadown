# marked-incremental

Experimental, opt-in token snapshots for append-only text with Marked 18.1.2. One instance holds one stream. The goal is equivalence with stock GFM at **every** prefix, including `TokensList.links`. Keep the package private during evaluation.

```sh
npm ci
node example.mjs
npm test
```

## Measured prototype results

[All 14 cases and raw data](results/README.md) · [Reproduction and limits](BENCHMARK.md) · [Previous results](https://github.com/himself65/marked-incremental/blob/21d6fe19f571008f53240d3576bb888483288410/results/README.md)

On an Apple M5 Max using Node 26.15.1, all 1,050 synthetic prefixes matched stock Marked, including link metadata and the HTML returned through `parse()`. For the table below, each multiplier compares the current prototype with a baseline measured in the same round. Above 1× favors this revision.

| Workload                                            | Tokens vs previous | Tokens vs VectoJS main | Full HTML vs previous | Full HTML vs stock Marked |
| --------------------------------------------------- | -----------------: | ---------------------: | --------------------: | ------------------------: |
| 500 rows, 72 updates                                |              1.02× |                 24.88× |                 0.98× |                     5.16× |
| 256 rows with CRLF                                  |             22.22× |                 22.65× |                 5.13× |                     5.14× |
| One paragraph with simple styled spans              |             19.23× |                 19.11× |                 8.56× |                     8.43× |
| Short plain paragraphs                              |              3.37× |                  2.99× |                 1.63× |                    12.94× |
| Definitions near the end                            |              1.18× |                  1.03× |                 1.23× |                     6.39× |
| Early and late definitions                          |              4.05× |                  4.06× |                 3.33× |                     3.22× |
| Mixed GFM                                           |              0.81× |                  0.95× |                 0.96× |                     6.12× |
| Single multilingual paragraph with ambiguous markup |              0.97× |                  1.01× |                 0.98× |                     0.96× |

The token benchmark uses 20 paired rounds. HTML uses 12 separate rounds and still renders the entire document. The favorable rich paragraph has simple closed spans separated by spaces. A harder paragraph with HTML, nested delimiters, escapes and links still needed 75 full reads in 79 updates. These are local CPU and wall-time tests. No UI was measured.

## Streaming tokens

```js
import { createIncrementalLexer } from 'marked-incremental';

const stream = createIncrementalLexer();
const before = stream.write('A | B\n--- | ---\n1 | **two**\n');
const after = stream.write('3 | four');
console.log(before[0].rows[0] === after[0].rows[0]); // true
const tokens = stream.end();
stream.reset();
```

- `write(chunk)` appends a string and returns the complete list for the current source, including unfinished syntax. Empty writes return the current list.
- `update(source)` accepts the whole source. It checks the prior prefix and starts fresh on replacement or truncation.
- `end()` reads the latest snapshot. There is no deferred correction pass. `reset()` releases stream state. An instance may keep receiving writes after a read.
- `stats` reports work since reset. `lexUnits` counts UTF-16 units passed to the block lexer, including repeated headers. `inlineUnits` counts direct inline suffix scans. Both measure work, independently of elapsed time.

Treat snapshots and their children as read-only. Copy them before mutation. A growing table gets a new table object and row array. Completed rows can retain their references. Holding every historical array can use quadratic space. A consumer that needs only the latest frame should drop older snapshots.

## Marked integration

```js
import { Marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';

const stream = createIncrementalLexer();
const parser = new Marked(stream.extension);
parser.parse('A');
parser.parse('A longer **answer**');
```

Use a dedicated parse-only instance per stream. The [provideLexer hook](https://marked.js.org/using_pro#hooks) receives the entire source from `parse()`. Rendering still processes the whole list. Inline parsing delegates to Marked. Direct `parser.lexer()` bypasses this hook and can install a tokenizer on that instance, disabling later reuse. Call the standalone API for tokens. The hook delegates non-stock grammars, custom tokenizers, renderers and token-consuming hooks to Marked. Fallback calls do not update the standalone snapshot.

## Scope

The implementation reuses snapshots at several levels.

- The block lexer resumes at verified top-level boundaries. An open GFM table reuses its header and completed rows. Marked sees the header, the unfinished line and new text, so it still decides where the table ends.
- A letter-initial single-line paragraph can reuse simple closed inline spans separated by spaces. The changed suffix goes to Marked. Ambiguous openers stop advancement. Appending a newline sends the paragraph back through the block lexer so it can turn into a heading or table.
- A narrow literal path handles single-line plain paragraphs separated by exactly one blank line, plus unindented open code fences. Unrecognized input returns to stock lexing.
- CR and CRLF are normalized incrementally. A possible new reference definition triggers a full pass. Safe top-level definitions can seed a fresh link dictionary on later writes. Ambiguous titles and nested definitions may require repeated full passes. Inline HTML can carry link state into later blocks, so the affected region stays live.

This is an experimental optimization against a pinned lexer. It does not sanitize HTML. Consumers remain responsible for handling untrusted input and output. There is no registry release.
