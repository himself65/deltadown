# Streamdown and Qwen Code comparison adapters

From the project root, after installing the locked dependencies, run

```sh
node bench/baselines/setup-streamdown-qwen.mjs
node bench/baselines/check-streamdown-qwen.mjs
```

Setup fetches the source and license files listed below from immutable GitHub commits, verifies SHA-256 digests, strips types using Node and creates local ESM modules in `.streamdown-qwen/`. Once cached, setup works offline. The generated sources and licenses stay together in the ignored directory and are excluded from the library package. Node 26 may print an experimental warning for the type stripper. Both projects are Apache-2.0 licensed ([Streamdown](https://github.com/vercel/streamdown/blob/c83503dd8d211d70844c1df84c10027d756d63a3/LICENSE), [Qwen Code](https://github.com/QwenLM/qwen-code/blob/36f7a033d347cf3910cccf3d3afc2cbf5cc78934/LICENSE)).

| Module | Factory | Output | Comparison |
|---|---|---|---|
| `streamdown.mjs` | `create()` | Raw `string[]` | Upstream block splitting only |
| `streamdown.mjs` | `createWithMarked()` | Marked tokens and `.links` | Local comparison composed from the upstream splitter and Marked |
| `qwen.mjs` | `create()` | CLI `Token[]` | Upstream streaming function, configured grammar, windowing, LRU and plain-text shortcuts |
| `qwen.mjs` | `createStock()` | `Token[]`, normally missing `.links` | Local control isolating upstream prefix decisions with stock Marked |

Every factory exposes `write(chunk)` and `reset()`. It accumulates the synthetic source string because both native APIs accept the entire prefix each time. Invoke one stream at a time. Recreating or resetting the adapter clears its upstream parse cache. For memory comparisons, use a fresh process for each arm and input. The upstream CLI uses a 500-entry LRU whose logical clear can leave references in internal arrays.

## Streamdown

[PR 608](https://github.com/vercel/streamdown/pull/608) · [pinned splitter](https://github.com/vercel/streamdown/blob/c83503dd8d211d70844c1df84c10027d756d63a3/packages/streamdown/lib/parse-blocks.tsx)

The splitter calls Marked block tokenization, merges raw blocks, and caches one document at module scope. It never tokenizes full inline content or renders React. We add a reset function to clear that cache outside the measured stream. Its raw strings may differ from the original Markdown because of newline normalization and token raw handling. For output checks, compare with uncached splitting under this API's own contract.

The optional `createWithMarked()` experiment reuses independently lexed unchanged leading groups by position, lexes every changed group with stock Marked, then flattens groups into an array with an empty null-prototype link dictionary. A single block or any `]:` triggers a document-wide Marked pass so definitions can affect earlier references. This is our adapter only. Exact prefix equivalence still needs measurement because split boundaries and normalization can affect semantics. The upstream package declares [Marked ^18.0.11](https://github.com/vercel/streamdown/blob/c83503dd8d211d70844c1df84c10027d756d63a3/packages/streamdown/package.json).

## Qwen Code

[Streaming state and function](https://github.com/QwenLM/qwen-code/blob/36f7a033d347cf3910cccf3d3afc2cbf5cc78934/packages/harness/cli/src/ui/utils/markdownTokenizer.ts#L276-L344) · [windowed lexer](https://github.com/QwenLM/qwen-code/blob/36f7a033d347cf3910cccf3d3afc2cbf5cc78934/packages/harness/cli/src/ui/utils/markdownWindowedLexer.ts)

The extraction drops unrelated ANSI formatting, color and UI imports, and code after the streaming function. Both Qwen source files share a separate ESM instance of the installed Marked package to isolate their global tokenizer configuration. The [CLI package](https://github.com/QwenLM/qwen-code/blob/36f7a033d347cf3910cccf3d3afc2cbf5cc78934/packages/harness/cli/package.json) declares Marked ^17.0.6 and mnemonist ^0.40.3. Our benchmark normalizes all variants to Marked 18.1.2 and uses mnemonist 0.40.3. These figures apply only to that configuration.

The native Qwen path copies or spreads token arrays, dropping list metadata. Its plain-text path, custom double-tilde rules, and oversized input safeguards can also change token contents. For example, a trailing LF can be included in the plain paragraph's text. Track metadata parity and element parity separately. The stock control replaces the entire CLI lexing layer with `marked.lexer`, preserving the exact upstream streaming algorithm. In that control, the full-source fallback for reference definitions can retain `.links`.

The adapter smoke check compares the two native streaming wrappers to direct calls into the pinned extracted functions for 201 prefixes. It also checks the optional splitter composition against Marked for those prefixes, verifies reset behavior, and checks that configuring Qwen leaves stock Marked unchanged.
