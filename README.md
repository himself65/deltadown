# marked-incremental

Experimental, opt-in token snapshots for append-only text with Marked 18.1.2. One instance holds one stream. The goal is equivalence with stock GFM at **every** prefix, including `TokensList.links`. Keep the package private during evaluation.

```sh
npm ci
node example.mjs
npm test
```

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
- `stats` reports work since reset. `lexUnits` counts UTF-16 units passed to Marked, including repeated headers. It does not predict elapsed time.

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

The lexer advances only at verified top-level token boundaries. It remembers an open table's header and completed rows. Marked lexes that header plus the unfinished line and incoming text to decide escaping, alignment, row boundaries and interruption. A narrow literal path also handles unambiguous single-line prose and unindented code fences. Rich inline syntax may still require re-lexing the whole paragraph. Reference definitions, carriage returns and possible HTML put the stream on the full path until reset. Neither invisible syntax repair nor incomplete-input decoration is part of the API.

This is an experimental optimization against a pinned lexer. It does not sanitize HTML. Consumers remain responsible for handling untrusted input and output. There is no registry release.
