# deltadown

## 1.1.0

### Minor Changes

- d670a90: With `cjkUrlBoundary`, link an address that starts with `www.` directly after a CJK character or full-width punctuation, as in `见www.example.com（官网）`. Marked wants a space before it, which Chinese and Japanese text does not have. A later address with `@` also no longer turns a part of `awww.example.com` into a link. Without the option nothing changes.
- 3ba59fc: Add `pendingTags`, off by default. With it, the component for one of your tags is drawn as soon as the name of the tag is complete, with `pending: true` and the attributes that have arrived. It stays mounted when the opening tag is complete. Use it to show a placeholder while a long address arrives.
- 100c7fb: Draw a table while its header is still arriving. Header cells appear one by one, with and without a space after the first pipe. Before, nothing was shown until the line below the header was complete. A line that starts with a pipe and turns out to be no table becomes text with the next line, or with the end of the stream.
- ffc296b: Say once on the console, in development only, when the installed version of Marked has no fast paths. The result is right with such a version, but every update reads the complete text again. The message names the versions to install.

### Patch Changes

- d60bdd6: Drop the space after U+2028 and U+2029 in a paragraph whose first line is indented, as Marked does.
- d9d1a3b: Show `<!` in ordinary text while it is streamed. Before, it hid the rest of its paragraph until the next block. It now waits only while a comment, a declaration or CDATA can still follow.
- 5aebde0: End a `<script>`, `<pre>`, `<style>` or `<textarea>` block at the end tag of any of these elements, as Marked does. Before, text after an end tag with another name could stay inside the HTML block while it was streamed.
- d60bdd6: Keep the text after an underscore that is directly before a star open, as in `a_*"* b`. How Marked reads that star depends on whether another underscore follows later. Before, the emphasis could stay when Marked no longer had it.

## 1.0.0

### Major Changes

- First public release. From here on, a breaking change to the public API needs a new major version.

### Minor Changes

- a5f082c: Add optional CJK emphasis, double-tilde strikethrough and full-width punctuation boundaries for bare URLs. Each option works independently with the streaming and one-shot APIs.
- 53d2c6d: Declare case-insensitive inline tags with attribute allowlists. Preserve literal pipes in complete tags inside GFM table cells and recognize self-closing tags.
- A page in a browser first loads a smaller parser: 38.6 kB instead of 49.0 kB for `@deltadown/react`, with Marked and gzip. The first stream loads the fast paths, 13 kB, in the background, and streams change to them between two writes. The tokens are the same before and after. Until then a long list or table is read again with every write. Import `deltadown/eager` to have everything from the start, as Node.js and React Native do.
- ea98ba0: Follow Marked 18.4.4. An open code block keeps the blank lines at its end, the text of a paragraph has no indentation, and neither a label nor a title of a definition crosses a blank line.
- 87242ab: Accept every Marked 18. Versions that the fast paths have been checked with, now 18.4.3 and 18.4.4, stay incremental. With any other version each write gives the complete text to Marked, so the tokens and the HTML are always those of the installed version. The new property `incremental` of a stream says which of the two applies.
- c6a173d: Reuse stable block structure when a late link definition changes earlier text. Keep matching objects when link targets do not change. The new `stats.rebindings` counter reports how many cross-block recoveries retained the prefix. Single-line blocks can now delegate just their inline text or a complex following block to Marked.
- 68ea863: Add `deltadown/view`: `createView` turns text that is still arriving into a small tree of elements, text and components that any framework can draw. A part that did not change is the same object as before. It closes open marks at the end, checks addresses and can read HTML. The packages for React, Vue, Svelte, Solid, Angular and vanilla JavaScript use it.
- df41cf2: Add per-stream token snapshots and a Marked 18.4.4 hook for progressive Markdown. Reuse completed blocks, table rows and simple inline spans. Reparse ambiguous input to preserve GFM semantics.
- 26235b4: Treat literal tags as atomic inline content. Expose incomplete openers through isPendingTag, withhold partial closing delimiters and release unfinished markup when its block ends.
- 3245c0d: Support opt-in literal stock and reference tags with an attribute allowlist, a completion flag, and a matching one-shot Marked extension.

### Patch Changes

- b0e5e4b: Reuse a completed list when a confirmed top-level list of the other kind follows it. This avoids repeated work on numbered steps with short indents after the ninth step.
- 39f6023: Filter settled inline jobs by changed reference labels and update affected table cells without replaying the full document. Preserve untouched rows and earlier snapshots.
- ea49487: Avoid a third block pass after failed speculation. Each write now sends at most twice the normalized prefix length to the block lexer. Nested inline processing and runtime costs remain input-dependent.
- f0a4683: Keep completed emphasis, deletion and code spans before CJK letters in paragraphs and plain list items, including text without spaces between spans.
- af70a90: Recognize simple unindented open fences and reuse code text on an exact closing line followed by a confirmed paragraph gap. Delegate ambiguous delimiters, escaped info strings and possible reference definitions to Marked. Reuse completed items in simple tight checkbox lists while preserving exact item separators.
- 257866e: Keep completed inline spans when a write finishes a paragraph and starts another block. Avoid redundant boundary scans and table probes, and skip unnecessary parsing of plain inline suffixes.
- 4e0367d: Keep settled items when a tight bullet list grows. Reuse a table at a confirmed blank separator and keep earlier blocks when a snapshot edits a list label. Preserve a trailing space when resuming bold list labels with Marked 18.4.
- 1f2aecf: Continue letter-led paragraph lines without repeating block lexing. Keep a final newline provisional so later hard breaks, headings and tables are interpreted at the correct prefix.
- 57d3ff3: Retain completed reference definitions when the next label begins on a new line. Preserve the first binding for duplicate labels and keep unfinished destinations and titles provisional.
- 7a444a7: Save a confirmed block boundary even when the same write starts the first definition. Later URL and title edits can then reuse earlier paragraphs and table cells.
- 4e0367d: Skip masking for declared tags surrounded by plain text. Continue a partly written bold list label without repeating block parsing, including when a chunk ends with spaces.
  
  Reuse the unchanged text and code spans before a final closed tag when a snapshot changes only its literal body. Refresh that tag in HTML even after skipped renders.
- 14b9812: Keep stable inline spans in the final item of a tight or loose list while more text arrives on the same line.
- 4f7dbc2: Append to confirmed type-6 HTML blocks until a blank line, including separators split across writes. Let Marked decide incomplete names and ambiguous tags.
- 3b99829: Append to custom HTML blocks after their opening line is complete. A blank line still returns control to Marked.
- f35bd83: Keep existing link bindings when a later table or paragraph finishes in the same write as a new definition. A duplicate in the live suffix cannot shadow a settled target or title.
- 0d6a012: Resume inside a literal text token and across confirmed paragraph lines. Preserve the prefix when it is safe to do so, including across Chinese punctuation, and replay possible email addresses, emphasis and character references intact.
- 4d4b4a2: Speed up streamed single-line paragraphs, headings and quotes with simple emphasis, code spans and links. Keep incomplete spans tentative and return to Marked when the surrounding syntax is ambiguous.
  
  Append literal words incrementally to plain ATX headings and unfinished formatting runs. Count whole-prefix block calls made when an empty table ends.
- 4e0367d: Avoid temporary two-character slices while scanning inline text. Copy the settled prefix once when a new chunk extends the last word.
- 6f08279: Keep earlier blocks when a heading, completed fence opener, confirmed list marker or full GFM table interrupts the previous block without a blank line.
- ecb42e5: Keep the settled parts of an indented final list item while streaming fenced code or additional paragraphs. Preserve list whitespace and return ambiguous continuations to Marked.
- 3620698: Rule out impossible definitions when an ordinary word follows a bare destination on the same line. Keep previously valid definitions live until Marked has withdrawn their bindings.
- 3cc15a7: Skip reference recovery for a closing bracket and colon when no earlier label can reach them. Check each marker independently across chunk and CRLF boundaries.
- 178623b: Keep the finished blocks inside quotes and list items, whatever those are, and the finished parts of paragraphs of several lines while links and declared tags arrive. Under `cjkEmphasis` an underscore inside a tag or link no longer makes each write read its paragraph again.
- 17062a1: Skip general inline tokenization for plain lines queued inside Marked blocks, including table cells and list items. Track the number of skipped jobs with `stats.plainJobs`.
- b57b687: Keep earlier text and hard breaks in literal multiline paragraphs. Update only the last text span and new lines, preserving the source for late URLs and formatting.
- 7c8b9b3: Reuse a child stream for explicitly marked blockquote lines, including paragraphs and lists. Lazy lines and ambiguous markers return to the outer lexer.
- 05ff334: Reuse completed siblings in more ordinary Markdown lists, including loose lists and items beginning with a link, code span or strong emphasis. Recognize list endings, ATX headings and horizontal rules earlier. Skip reference recovery for punctuation after ordinary links. Resume after closed inline anchors and nested code fences with local reference-like markers. Revisit prior links when a new definition changes their meaning.
- 04b7821: Keep the full message when lexing throws. A subsequent write, even an empty one, retries the accepted source. Reduce retained memory for long lists, links, tables and code fences. Avoid repeated full parsing after a code block with bracketed type annotations or slices.
- 0aaa737: Reuse settled literal spans and tagged table rows. Append plain content and closing fragments directly to a live tag, and account for nested quote line endings when a leaf closes.
- bc6a634: Reuse unchanged HTML fragments in the stock Marked hook. Reduce repeated work for formatted table cells, inline markup and open code and HTML blocks. Add the table recognition counter to the work statistics.
- cc00ec4: Reuse completed items in simple loose and nested GFM task lists. Handle common inline formatting next to Chinese, Japanese and Korean text without a full inline pass. Keep completed inline links and linked images when another link streams in. Resume after non-anchor HTML and consecutive indented definitions.
- 0fe39e6: Keep settled blocks when a formatter replaces the open tail and its boundary is still valid. Fall back on ambiguous edits and retry failures from the complete replacement. Keep a possible multiline reference label with the paragraph above a table.
- f685496: Reuse earlier paragraphs that begin with a simple shortcut reference and literal prose. Rebinding or withdrawing that reference now avoids a separate inline parse of each paragraph.
- e3ec4dd: Reuse formatted cells within a streaming table, scan pipe-led rows directly, and preserve completed strong labels at the start of a paragraph. Show exact closing fences immediately and reconsider the closing line if more text arrives.
- 4e0367d: Avoid re-reading the preceding list item when a stream pauses on the bullet or the line break before it. Ambiguous markers still use the full list grammar.
- d4f300e: Keep streamed code incremental across short runs of backticks and tildes. Avoid repeated reference recovery for index signatures inside a confirmed open fence when no earlier label can cross its boundary. Reuse simple formatting in queued list text and table cells. Count locally formatted queue entries in `stats.spanJobs`.
- 46f7ac0: Reuse completed siblings in tight lists and render unchanged list items from the cache. Preserve Marked’s trailing spaces and restart if the list becomes loose.
- e45cc20: Keep tag examples inside inline raw HTML code, pre and script elements intact, even before a tag closes.
- f0331fb: Append literal ASCII prose containing file names and estimates such as `~5`. Replay the complete paragraph when a potential deletion closer arrives.
