# marked-incremental

Experimental, opt-in token snapshots for append-only text with Marked 18.1.2. One instance holds one stream. The goal is equivalence with stock GFM at **every** prefix, including `TokensList.links`. Keep the package private during evaluation.

```sh
npm ci
node example.mjs
npm test
```

## Measured prototype results

[Full report](results/README.md) · [Reproduction and limits](BENCHMARK.md)

On one Apple M5 Max using Node 26, all 533 synthetic updates matched stock Marked including link metadata. The strongest result is an open GFM table. In the 500-row case the same 17,723 unchanged row occurrences kept their object identity. The per-write p95 fell from 2.68 ms on the pinned VectoJS main snapshot to 0.108 ms. Sampled peak heap fell from 16.22 MiB to 4.90 MiB. After GC both held about 2 MiB above their empty streams.

| Input                      | Incremental | VectoJS main | Paired speedup |
| -------------------------- | ----------: | -----------: | -------------: |
| 500 rows, 72 updates       |     3.71 ms |     93.47 ms |         24.21× |
| 200 rows, 83 random chunks |     2.93 ms |     48.09 ms |         17.75× |
| Mixed GFM                  |     0.99 ms |      1.14 ms |          1.12× |
| Late definitions           |     6.30 ms |      5.16 ms |          0.71× |
| Short paragraphs           |     0.73 ms |      0.58 ms |          0.91× |

Each time is a median over 18 streams. The multiplier is computed per paired round, then summarized. Open rich paragraphs still require full re-lexing and can be slower than unmodified Marked. This measures token production only. See the report for all cases, CPU, p95, heap, fallback, raw samples and baselines with other output contracts.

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
