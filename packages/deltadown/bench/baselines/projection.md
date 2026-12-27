# HaarNess projection

[Upstream source](https://github.com/haarness/haarness/blob/9b5f594ef46b24734fcb68d5071b0c26c8280c88/apps/desktop/src/renderer/markdown-project.ts) · [Dependency](https://github.com/haarness/haarness/blob/9b5f594ef46b24734fcb68d5071b0c26c8280c88/apps/desktop/package.json) · [License](https://github.com/haarness/haarness/blob/9b5f594ef46b24734fcb68d5071b0c26c8280c88/LICENSE) · [Adapter](projection.mjs) · [Driver](../projection.mjs)

The application declares Marked `^16.3.0`. This control uses the pinned projector on Marked 18.1.2 to share one engine with the other measurements. This is a port of the parser workload. We did not time the desktop application.

Each update calls `projectMarkdown(previous, fullSource, true, false)` with live mode on and line breaks off. The projector reopens its tail, checks that raw tokens cover the input and applies its own handling of tags and nested links. The adapter retains HTML through the old stable cut when the projector carried that prefix over by identity. It appends all remaining block strings, including the provisional tail. The [same timer](../snapshot.mjs) consumes the UTF-8 byte length of that complete output for both implementations. A separate non-live close and DOM patching are outside timing.

## Cache policy

The upstream module shares rendered blocks across messages, capped at 256 entries and a size budget. This matters when replaying identical synthetic inputs.

- **Shared cache** uses that behavior unchanged. Replays can reuse HTML from prior repetitions of the same message, including the audit and warmups.
- **Empty cache** clears the map and its size counter before each independent stream. It retains normal caching within the stream. The adapter appends one benchmark-only function to a verified copy of the source. No parsing or rendering code is replaced.

Both modes use four warmups and twelve alternating pairs. Before timing, each gets a separate comparison to complete Marked HTML on every prefix. The second audit starts with the first audit’s cache. A single mismatch excludes that entire document for that mode. The upstream sources and license live under an ignored directory. Neither ships in the library.

## Other related work

[Agent Overflow](https://github.com/randalmurphal/agent-overflow/blob/7dbde9761e280017fb96399047bc2d99852a1a5f/frontend/src/lib/markdown/parser/incrementalLex.ts#L235-L249) already [merges rows and reuses tokens](https://github.com/randalmurphal/agent-overflow/blob/7dbde9761e280017fb96399047bc2d99852a1a5f/frontend/src/lib/markdown/parser/incrementalLex.merge.ts). It takes one growing block with a separate document scope and returns its own [Streamdown tokens](https://github.com/randalmurphal/agent-overflow/blob/7dbde9761e280017fb96399047bc2d99852a1a5f/frontend/src/lib/markdown/parser/lexer.ts). We have no equivalent whole-document timing for it. Row reuse alone is an existing technique.
