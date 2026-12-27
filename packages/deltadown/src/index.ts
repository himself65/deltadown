import {
  getDefaults,
  Lexer,
  type Links,
  Marked,
  type MarkedExtension,
  type MarkedOptions,
  type Token,
  type Tokens,
  type TokensList,
} from 'marked';
import {
  canResume,
  definitionRun,
  endsLabel,
  localMarkers,
  preservesCut,
  splitAt,
} from './boundaries.js';
import { createCompleteStream, noStats } from './complete.js';
import { compileGrammar, type Grammar, type MarkdownOptions } from './grammar.js';
import { extensionFor } from './hook.js';
import {
  classifyInline,
  continueParagraph,
  editTagBody,
  extendInline,
  type OpenInline,
} from './inline.js';
import { classifyItemBody, extendItemBody, type OpenItemBody } from './item-body.js';
import {
  afterListBreak,
  appendSibling,
  classifyList,
  extendList,
  type OpenList,
  spacedList,
} from './item-tail.js';
import { resumeList, resumeNestedTasks } from './list.js';
import {
  classifyLiteral,
  closeFence,
  extendLiteral,
  type OpenLiteral,
  paragraphs,
} from './literals.js';
import { classifyQuote, extendQuote, type OpenQuote } from './quote.js';
import { labelsClosed, rebind, startsLocally } from './references.js';
import { appendPrefix, detach, isToken, type Prose, retain, withLinks } from './snapshot.js';
import { BlockLexer, simpleBlocks } from './spans.js';
import { classifyTable, extendTable, type OpenTable } from './table.js';
import { flatTags, inlineReader } from './tag-inline.js';
import type { IncrementalLexer, LexerStats } from './types.js';
import { supportsMarked } from './versions.js';
import { syntaxExtension, syntaxOf, withSyntax } from './with-syntax.js';

export {
  type FootnoteReferenceToken,
  type FootnoteToken,
  isFootnote,
  isFootnoteReference,
  isMath,
  type MathToken,
} from './atoms.js';
export type { MarkdownOptions } from './grammar.js';
export { isPendingTag, isTag, type PendingTag, type TagRules, type TagToken } from './tags.js';
export type { IncrementalLexer, LexerStats } from './types.js';

type OpenBlock = OpenItemBody | OpenQuote | OpenLiteral | OpenTable | OpenInline | OpenList;

function classify(
  token: Token,
  links: Links | undefined,
  grammar: Grammar | undefined,
): OpenBlock | undefined {
  if (!links && isToken(token, 'blockquote')) return classifyQuote(token);
  if (isToken(token, 'table')) return classifyTable(token, !!links, !!grammar?.tags);
  if (isToken(token, 'list')) {
    // The end of a plain line has a cheaper path, but gives up at a line feed.
    const body = !links && token.items.at(-1)?.raw.includes('\n') && classifyItemBody(token);
    if (body) return body;
    return (
      classifyList(token, !!links, grammar?.cjk) ?? (links ? undefined : classifyItemBody(token))
    );
  }
  return classifyLiteral(token) ?? (!links ? classifyInline(token, grammar) : undefined);
}

/** Create an isolated stream for stock GFM or a declarative grammar. Snapshots share immutable subtrees. */
export function createIncrementalLexer(settings?: MarkdownOptions): IncrementalLexer {
  const grammar = settings && compileGrammar(settings);
  const stream = supportsMarked()
    ? createStream(undefined, grammar)
    : createCompleteStream(grammar?.extension);
  const syntax = settings && syntaxOf(settings);
  if (!syntax) return stream;
  return withSyntax(stream, syntax, new Marked(syntaxExtension(settings)).defaults, () =>
    createIncrementalLexer({ ...settings, footnotes: false }),
  );
}

/** A stateless Marked extension for one-shot parsing with the same grammar. */
export function createMarkdownExtension(options: MarkdownOptions): MarkedExtension {
  if (!syntaxOf(options)) return compileGrammar(options).extension;
  const extension = syntaxExtension(options);
  const inline = extension.hooks?.provideLexer;
  return {
    ...extension,
    hooks: {
      provideLexer(block) {
        if (block) return (source) => createIncrementalLexer(options).write(source);
        // oxlint-disable-next-line typescript/unbound-method -- A static method that does not use `this`.
        return inline?.call(this, false) ?? Lexer.lexInline;
      },
    },
  };
}

/** What a child stream continues: the body of a quote or of a list item. */
interface Parent {
  stats: LexerStats;
  options: MarkedOptions;
  item: boolean;
  /** Marked reads the lines of an item in a different way when a quote is around it. */
  quoted: boolean;
  text: string;
  blocks: Token[];
}

// A projected child never lexes on the same write as its parent, so both can
// use one tokenizer. Include the child's lexer work in the parent's counters,
// but count the write only once.
function createStream(parent?: Parent, grammar?: Grammar): IncrementalLexer {
  // Marked reads the blocks of an item in a mode of its own, in which each line of
  // prose is a text token.
  const top = !parent?.item;
  const quoted = !!parent?.quoted;
  let options: MarkedOptions;
  let stats: LexerStats;
  let source: string;
  let normalizedLength: number;
  let firstBracket: number;
  let snapshot: TokensList;
  // snapshot.slice(0, count) is stable. The remaining tokens correspond
  // to tail after newline normalization. Only one block can be open.
  let count: number;
  let tail: string;
  let open: OpenBlock | undefined;
  // Candidate exact closer without any following LF. Tail retains
  // the complete source in case the next write reopens the code.
  let provisional: Tokens.Code | undefined;
  let links: Links | undefined;
  let failed: boolean;
  let recovering: boolean;
  let previousCR: boolean;
  let bracket: boolean;

  function lex(text: string): TokensList {
    // All block calls receive a subset of the normalized input. A
    // table interruption can include the whole header and every row.
    if (!parent && text.length === normalizedLength) stats.full++;
    stats.lexCalls++;
    stats.lexUnits += text.length;
    const lexer = new BlockLexer(options);
    lexer.state.top = top;
    lexer.state.inBlockquote = quoted;
    // Definitions resolve from the start of the document. Never give a
    // mutable lexer the dictionary owned by an earlier snapshot.
    if (links) Object.assign(lexer.tokens.links, links);
    const tokens = lexer.lex(text);
    stats.plainJobs += lexer.plainJobs;
    stats.spanJobs += lexer.spanJobs;
    return tokens;
  }

  function lexInline(text: string): Token[] {
    const tags = !links && grammar?.tags && text.includes('<') ? grammar.tags : undefined;
    if (tags) {
      const spans = flatTags(tags, text, true);
      if (spans) return spans;
    }
    stats.inlineCalls++;
    stats.inlineUnits += text.length;
    if (tags) return inlineReader(tags, text, options);
    if (!links) return Lexer.lexInline(text, options);
    const lexer = new Lexer(options);
    Object.assign(lexer.tokens.links, links);
    return lexer.inlineTokens(text);
  }

  function clearCursor(): void {
    options = parent?.options ?? (grammar ? new Marked(grammar.extension).defaults : getDefaults());
    source = tail = '';
    normalizedLength = 0;
    firstBracket = Infinity;
    count = 0;
    open = provisional = links = undefined;
    failed = recovering = previousCR = bracket = false;
  }

  function reset(): void {
    clearCursor();
    stats = parent?.stats ?? noStats();
    snapshot = new Lexer(options).tokens;
  }

  function showCloser(code: Tokens.Code, gap: string): TokensList {
    provisional = code;
    tail = code.raw + gap;
    const tokens = count ? snapshot.slice(0, count) : [];
    tokens.push(gap.length === 1 ? { ...code, raw: tail } : code);
    if (gap.length === 2) tokens.push({ type: 'space', raw: gap });
    snapshot = withLinks(tokens, snapshot.links);
    return snapshot;
  }

  // Only consult old labels on an actual boundary. A closed link in a
  // settled block cannot reach through a bracket-free tail. Definitions
  // are handled by recovery before this path can run.
  function independentExit(chunk: string, gap: string): boolean {
    if (parent || links) return false;
    if (firstBracket === Infinity) return true;
    return (
      count > 0 &&
      chunk.includes(gap) &&
      !chunk.includes('[') &&
      !tail.includes('[') &&
      labelsClosed(snapshot, count)
    );
  }

  function extend(
    state: OpenBlock,
    chunk: string,
  ): { tokens: TokensList; next?: OpenBlock } | undefined {
    if (state.kind === 'quote') {
      const next = extendQuote(state, chunk, (text, blocks) =>
        createStream({ stats, options, item: false, quoted: true, text, blocks }, grammar),
      );
      if (next) return { tokens: withLinks([next.token], snapshot.links), next };
      return;
    }
    if (state.kind === 'item-body') {
      const result = extendItemBody(state, chunk, snapshot.links, (text, blocks) =>
        createStream({ stats, options, item: true, quoted, text, blocks }, grammar),
      );
      // The child counts its own writes, but it does not see a gap yet.
      if (result && !chunk.trim()) stats.literals++;
      return result;
    }
    if (state.kind === 'list') {
      const result = extendList(state, chunk, snapshot.links, lexInline);
      if (!result && independentExit(chunk, '\n')) {
        const tokens = appendSibling(state, chunk, snapshot.links, lex, lexInline);
        if (tokens) return { tokens };
      }
      if (result && !state.inline) stats.literals++;
      return result;
    }
    if (state.kind === 'table') {
      const result = extendTable(
        state,
        chunk,
        lex,
        lexInline,
        snapshot.links,
        stats,
        !!grammar?.tags,
        independentExit(chunk, '\n\n'),
      );
      if (result) stats.tables++;
      return result;
    }
    const next =
      state.kind === 'inline' ? extendInline(state, chunk, lexInline) : extendLiteral(state, chunk);
    if (!next) return;
    if (next.kind !== 'inline') stats.literals++;
    return { tokens: withLinks([next.token], snapshot.links), next };
  }

  // A definition can end in this chunk only if a label could start at the last bracket before it.
  function defines(chunk: string): boolean {
    if (firstBracket === Infinity) return false;
    const split = bracket && chunk.startsWith(':');
    if (!split && !chunk.includes(']:')) return false;
    const text = tail + chunk;
    const start = normalizedLength - text.length;
    const local = text.indexOf('[');
    let closed: boolean | undefined;
    let at = text.indexOf(']:', Math.max(0, tail.length - Number(split)));
    for (; at >= 0; at = text.indexOf(']:', at + 1)) {
      // A later '[' in the same write cannot open this label. A label
      // may cross a blank line, so check the stable prefix as well.
      if (firstBracket >= start + at || !endsLabel(text, at)) continue;
      if (local >= 0 && local < at) return true;
      closed ??= labelsClosed(snapshot, count);
      if (!closed) return true;
    }
    return false;
  }

  function write(chunk: string): TokensList {
    if (typeof chunk !== 'string') throw new TypeError('Expected a string chunk');
    // A failed lex may have changed the tail without moving the cut.
    // Replay the raw source, including the failed chunk and any split CRLF.
    // Keep the last good snapshot and cumulative counters until a retry succeeds.
    const retry = failed;
    if (retry) {
      chunk = source + chunk;
      clearCursor();
    }
    if (!chunk) return snapshot;
    try {
      return apply(chunk, retry);
    } catch (error) {
      failed = true;
      throw error;
    }
  }

  function apply(chunk: string, retry: boolean): TokensList {
    if (!parent) stats.writes++;
    // Match Marked's normalization before using offsets. Keep the raw
    // source separately for update() and document-wide recovery.
    source += chunk;
    if (previousCR && chunk.startsWith('\n')) chunk = chunk.slice(1);
    previousCR = chunk.endsWith('\r');
    if (!chunk) return snapshot;
    if (chunk.includes('\r')) chunk = chunk.replace(/\r\n?/g, '\n');
    if (firstBracket === Infinity) {
      const index = chunk.indexOf('[');
      if (index >= 0) firstBracket = normalizedLength + index;
    }
    normalizedLength += chunk.length;
    // Definitions belong to the whole document, so only its stream looks for them.
    recovering ||= !parent && defines(chunk);
    bracket = chunk.endsWith(']');

    // Keep one block pass in reserve for the final fallback. Never
    // stack a second speculative pass on a rejected table or list.
    const initialCalls = stats.lexCalls;
    let closed: Prose | Tokens.Code | undefined;
    let skip = 0;
    if (provisional) {
      const code = provisional;
      provisional = undefined;
      if (!recovering) {
        const gap = tail.slice(code.raw.length) + chunk;
        if (gap === '\n' || gap === '\n\n') return showCloser(code, gap);
        if (gap.startsWith('\n\n') && !/\s/.test(gap.charAt(2))) {
          closed = code;
          chunk = gap;
          skip = 2;
        }
      }
    }
    // A reference label can cross a blank line and swallow a fence.
    // Skip recovery for e.g. TypeScript index signatures only if no
    // earlier label can cross the fence and no closer is possible.
    if (open?.kind === 'fence') {
      const start = normalizedLength - chunk.length - tail.length;
      let safe = !recovering || firstBracket >= start;
      if (!safe) {
        open.identity.labelsClosed ??= labelsClosed(snapshot, count);
        safe = open.identity.labelsClosed;
      }
      const next = safe ? extendLiteral(open, chunk) : undefined;
      if (next) {
        recovering = false;
        stats.literals++;
        open = next;
        tail = next.token.raw;
        const tokens = count ? snapshot.slice(0, count + 1) : [];
        tokens[count] = next.token;
        snapshot = withLinks(tokens, snapshot.links);
        return snapshot;
      }
      const code = recovering ? undefined : closeFence(open, chunk);
      open = undefined;
      if (code) {
        const lf = code.raw.length - tail.length;
        if (chunk.length - lf <= 2) return showCloser(code, chunk.slice(lf));
        closed = code;
        skip = lf + 2;
      }
    }

    let local: TokensList | undefined;
    let rebound: TokensList | undefined;
    if (retry) {
      // Force exactly one fresh lex. Only a real reference marker
      // should keep the stream in reference recovery on later writes.
      tail = chunk;
      local = lex(tail);
    } else if (recovering) {
      open = undefined;
      stats.fallback++;
      tail += chunk;
      if (count && (startsLocally(tail) || localMarkers(tail))) {
        // A sibling cut is still independent when all potential labels
        // start in the suffix and both link dictionaries remain empty.
        const first = snapshot[count];
        if (!links && isToken(first, 'list') && !Object.keys(snapshot.links).length) {
          local = resumeList(first, tail, lex, true);
        }
        // If a sibling probe already failed, go straight to full replay.
        // A separate tail pass could still fail on an earlier HTML anchor.
        if (!local && stats.lexCalls === initialCalls) local = lex(tail);
        if (local) rebound = rebind(snapshot, count, local, options, stats);
      }
      if (rebound) stats.rebindings++;
      else {
        local = links = undefined;
        count = 0;
        tail = source.replace(/\r\n?/g, '\n');
      }
    } else {
      let result: ReturnType<typeof extend>;
      if (
        !links &&
        open &&
        (open.kind === 'inline' || open.kind === 'plain') &&
        ((open.kind === 'inline' && open.lines) || chunk.includes('\n'))
      ) {
        const progress = continueParagraph(open, chunk, lexInline, grammar);
        if (progress?.kind === 'closed') {
          closed = progress.token;
          skip = progress.skip;
        } else if (progress) {
          result = { next: progress, tokens: withLinks([progress.token], snapshot.links) };
        }
      } else if (open) {
        result = extend(open, chunk);
      }
      if (result?.next) {
        open = result.next;
        tail =
          open.kind === 'list' || open.kind === 'item-body'
            ? open.token.raw + open.spaces
            : open.token.raw;
        snapshot = appendPrefix(snapshot, count, result.tokens);
        return snapshot;
      }
      local = result?.tokens;
      tail = closed ? chunk.slice(skip) : tail + chunk;
    }
    if (!local && !recovering && !links && stats.lexCalls === initialCalls) {
      const first = snapshot[count];
      const list = isToken(first, 'list') ? first : undefined;
      if (list && !list.items[0]?.task) {
        if (
          !parent &&
          !closed &&
          firstBracket === Infinity &&
          list.raw.endsWith('\n') &&
          list.raw.length + chunk.length === tail.length
        )
          local = afterListBreak(list, chunk, lex);
        if (!local && stats.lexCalls === initialCalls) local = resumeList(list, tail, lex);
      } else {
        if (top) local = paragraphs(tail, closed !== undefined);
        if (local) stats.paragraphs++;
        else if (top) local = simpleBlocks(tail, lex, lexInline, first);
        if (!local && list && stats.lexCalls === initialCalls)
          local = resumeNestedTasks(list, tail, lex);
      }
    }
    local ??= lex(tail);

    // Only restore identities in a region whose link context is unchanged.
    if (!recovering && !closed && !retry) retain(snapshot, count, local);
    snapshot = rebound ?? appendPrefix(snapshot, count, local, closed);
    if (closed) count += 2;
    const cut = splitAt(local, tail);
    if (recovering) {
      if (!canResume(local, cut, tail)) {
        if (local[0]?.type === 'def' && local.length > 1) {
          const run = definitionRun(local, tail, links);
          if (run) {
            count += run.index;
            tail = tail.slice(run.offset);
            links = run.links;
            return snapshot;
          }
        }
        // A single write can finish a table and start more definitions.
        // The new prefix contributes no bindings, so retain the existing
        // dictionary. The fresh [ prevents a label from crossing this cut.
        // Recovery stays active until the suffix can be sealed.
        if (cut.index && tail[cut.offset] === '[' && tail.indexOf(']:') >= cut.offset) {
          count += cut.index;
          tail = tail.slice(cut.offset);
          return snapshot;
        }
        // The opening line and a ]: may arrive in the same chunk.
        // Only a whole-document pass can establish this new boundary.
        const last = local[cut.index];
        if (
          count ||
          local.length !== cut.index + 1 ||
          !isToken(last, 'code') ||
          last.raw !== tail.slice(cut.offset)
        )
          return snapshot;
        const fence = classifyLiteral(last);
        if (fence?.kind !== 'fence') return snapshot;
        // An earlier ]: might instead begin an unfinished definition title.
        if (firstBracket < cut.offset) {
          if (tail.indexOf(']:') < cut.offset || !labelsClosed(local, cut.index)) return snapshot;
          fence.identity.labelsClosed = true;
        }
        count = cut.index;
        tail = last.raw;
        open = fence;
        recovering = false;
        return snapshot;
      }
      recovering = false;
      if (Object.keys(snapshot.links).length) links = snapshot.links;
    }
    settle(cut);
    return snapshot;
  }

  function settle(cut: { offset: number; index: number }): void {
    count += cut.index;
    tail = tail.slice(cut.offset);
    const last = snapshot.at(-1);
    open =
      snapshot.length === count + 1 && last?.raw === tail
        ? classify(last, links, grammar)
        : undefined;
    if (!open && !links && tail.endsWith(' '))
      open = spacedList(snapshot, count, tail, grammar?.cjk);
  }

  function replace(input: string): TokensList {
    if (
      !parent &&
      !failed &&
      !recovering &&
      !links &&
      firstBracket === Infinity &&
      grammar?.tags &&
      open?.kind === 'inline'
    ) {
      const next = editTagBody(open, source, input);
      if (next) {
        const tokens = snapshot.slice();
        tokens[count] = next.token;
        snapshot = withLinks(tokens, snapshot.links);
        stats.writes++;
        normalizedLength += input.length - source.length;
        open = next;
        tail = next.token.raw;
        return snapshot;
      }
    }
    if (
      !count ||
      failed ||
      recovering ||
      links ||
      !preservesCut(source, tail, input, isToken(snapshot[count], 'list'))
    ) {
      reset();
      return write(input);
    }

    // Re-enter the normal write path at a neutral block boundary. Discard
    // every tentative object, including list and table cursors. The prefix
    // ends with LF, so it cannot carry a CR or a pending closing bracket.
    const offset = source.length - tail.length;
    snapshot = withLinks(snapshot.slice(0, count), snapshot.links);
    source = input.slice(0, offset);
    normalizedLength = offset;
    if (firstBracket >= offset) firstBracket = Infinity;
    tail = '';
    open = provisional = undefined;
    bracket = false;
    try {
      return write(detach(input.slice(offset)));
    } catch (error) {
      // A replacement failure must never expose a partial snapshot.
      // write() already recorded the new source for the next full retry.
      snapshot = new Lexer(options).tokens;
      throw error;
    }
  }

  function update(input: string): TokensList {
    if (typeof input !== 'string') throw new TypeError('Expected a string snapshot');
    const result = input.startsWith(source)
      ? write(source.length ? detach(input.slice(source.length)) : input)
      : replace(input);
    // Keep the caller's complete string. Reconstructing it from substrings
    // can otherwise force a second flatten on the next startsWith().
    source = input;
    return result;
  }

  reset();
  if (parent) {
    source = tail = parent.text;
    normalizedLength = tail.length;
    snapshot = withLinks(parent.blocks, {});
    settle(splitAt(snapshot, tail));
  }
  return {
    incremental: true,
    write,
    update,
    reset,
    end: () => snapshot,
    get stats() {
      return { ...stats };
    },
    extension: extensionFor(
      update,
      () => (open?.kind === 'inline' || open?.kind === 'fence' ? open : undefined),
      grammar && (() => options),
    ),
  };
}
