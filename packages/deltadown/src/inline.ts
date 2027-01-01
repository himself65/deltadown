import type { Token, Tokens } from 'marked';
import { plainSpans } from './blocks.js';
import type { Grammar } from './grammar.js';
import { hasLinkCursor } from './link-run.js';
import { literalTail, type OpenLiteral } from './literals.js';
import { detach, isProse, isToken, type Prose } from './snapshot.js';
import { simpleSpans } from './spans.js';
import { isOpenTag, isPendingTag, isTag, type TagToken } from './tags.js';

export interface OpenInline {
  kind: 'inline';
  token: Prose;
  /** First unsettled token, paired with the source still needed for it. */
  index: number;
  pending: string;
  /** Settled start of the text token at that index. Pending excludes it. */
  head?: Tokens.Text;
  lines?: boolean;
  /** The final LF belongs to raw only. */
  held?: boolean;
  /** Last three literal units for detecting a split bare URL. */
  proseTail?: string;
  /** Emphasis follows the CJK rules, which let more underscores open a span. */
  cjk?: boolean;
  /** Additional paragraph rules. List items only carry the emphasis flag. */
  grammar?: Grammar;
  /** Only consecutive safe edits share the checked closing delimiter. */
  editClose?: string;
  /** An open literal at the very end, possibly followed by part of its closer. */
  literal?: { tag: TagToken; held: string };
}

// Advance only over already-tokenized spans. The caller excludes inherited definitions.
const opener = /[\\`[*_~<]/;

// The first alternatives cannot open a span, whatever follows: an
// underscore after a letter or number, a delimiter run before white space, a
// backslash before a letter, number or space and "< ". Without definitions a
// pair of brackets is literal unless a destination or another label follows it.
// Marked reads a single UTF-16 unit before an underscore, so a letter that
// takes two of them does not count.
// How Marked reads a star after such an underscore depends on whether another
// underscore follows anywhere later. The end of the text can hide that star.
const live =
  /(?<=[\p{L}\p{N}])(?<![\u{10000}-\u{10ffff}])_+(?![_*]|$)|(?:\*+|_+|~+)(?=\s)|\\(?=[\p{L}\p{N} ])|<(?= )|\[(?:[^[\]\\\x60*_~<]|(?<=[\p{L}\p{N}])(?<![\u{10000}-\u{10ffff}])_)*\](?=[^([])|([\\\x60[*_~<])/gu;

/** Position of the first character that could still open a span, or the length. */
function firstOpener(raw: string, cjk?: boolean, doubleTilde?: boolean): number {
  if (!opener.test(raw)) return raw.length;
  // After a CJK letter an underscore can open a span before punctuation.
  const underscore = cjk ? raw.indexOf('_') : -1;
  if (underscore >= 0) raw = raw.slice(0, underscore);
  live.lastIndex = 0;
  for (let hit = live.exec(raw); hit; hit = live.exec(raw)) {
    if (!hit[1]) continue;
    // A trailing tilde can still become a pair on the next write.
    if (doubleTilde && hit[1] === '~' && hit.index + 1 < raw.length && raw[hit.index + 1] !== '~')
      continue;
    return hit.index;
  }
  return raw.length;
}

// No URL, address or hard break crosses the start of a word. Marked also
// looks at the character before a delimiter run: white space there is the same
// as the start of its input, but full-width punctuation is not. The CJK rules
// look past a variation selector as well. After punctuation "www." is text without
// cjkUrlBoundary, but at the start of an input it is a URL.
// The sticky match reads exactly two UTF-16 units. Always set the
// cursor here so consecutive streams cannot inherit a previous match.
const word = /(?:[ \n]\S|[，。、：；！？（）《》“”](?![\ufe00-\ufe0fwW])[^\s\\\x60[*_~<])/y;

/** Last word start in this text without a possible opener before it, or 0. */
function lastWord(raw: string, limit: number): number {
  for (let at = Math.min(limit, raw.length - 1); at > 0; at--) {
    word.lastIndex = at - 1;
    if (word.test(raw)) return at;
  }
  return 0;
}

// No block starts with one of these, so the line is paragraph text at the
// start of a block and after a line of a paragraph. A run of up to two
// delimiters needs the character after it, and a number needs one that
// rules out a list marker. A definition always passes the marker check first.
const textLine =
  '(?:[^\\s#*+\\-0-9:<=>_\x60|~]|\\*{1,2}[^\\s*]|_{1,2}[^\\s_]|\x60{1,2}[^\x60]|~{1,2}[^~]|[-+][\\p{L}\\p{N}]|\\d+(?:[^\\d.)]|[.)]\\S))';
const startsText = new RegExp(`^ {0,3}${textLine}`, 'u');

function selfContained(token: Token): boolean {
  if (isToken(token, 'em') || isToken(token, 'strong') || isToken(token, 'del')) {
    // A single paired run, possibly nested emphasis using the same marker.
    return (
      !opener.test(token.text) ||
      (token.type === 'em' &&
        token.tokens.length === 1 &&
        isToken(token.tokens[0], 'strong') &&
        token.raw.startsWith(token.text.charAt(0)) &&
        token.tokens[0].raw === token.text &&
        !opener.test(token.tokens[0].text))
    );
  }
  if (isToken(token, 'codespan') || isToken(token, 'escape') || isToken(token, 'br')) {
    // Marked masks a complete code span (including nested shorter ticks)
    // and escaped punctuation before matching emphasis.
    return true;
  }
  if (isToken(token, 'html')) {
    // Never commit an anchor or raw-text opener. The following inline
    // run must start with the same state as a new stock lexer.
    return (
      'inLink' in token &&
      !token.inLink &&
      !token.inRawBlock &&
      /^<\/?[a-zA-Z][a-zA-Z0-9-]*>$/.test(token.raw)
    );
  }
  // A linked image is the usual form of a badge.
  const image = isToken(token, 'link') && token.tokens.length === 1 ? token.tokens[0] : undefined;
  if (isToken(token, 'link') && isToken(image, 'image') && token.text === image.raw) {
    return (
      selfContained(image) &&
      selfContained({ ...token, text: '', raw: token.raw.replace(image.raw, () => '') })
    );
  }
  if (isToken(token, 'link') || isToken(token, 'image')) {
    if (token.type === 'link' && token.autolink) {
      // Do not allow openers of code, link or HTML masks in the URL.
      return !opener.test(token.raw);
    }
    // Require a simple label and literal destination, optionally one
    // level of balanced parentheses and an unescaped quoted title.
    const prefix = token.type === 'image' ? '!' : '';
    const title = token.title ? ` "${token.title}"` : '';
    return (
      !/[[\]\\`<]/.test(token.text) &&
      !/[\s()[\]\\`<>]/.test(token.href.replace(/\([^()]*\)/g, '')) &&
      !/[[\]\\`<>]/.test(token.href) &&
      !/[()[\]\\`<>"]/.test(token.title ?? '') &&
      token.raw === `${prefix}[${token.text}](${token.href}${title})`
    );
  }
  return false;
}

// The next text can start with a space (optionally after punctuation) or
// with any complete character that cannot extend the span before it. Two
// halves of a surrogate pair can arrive in different writes. A line feed
// needs the next line's first character, since a hard break looks ahead.
const settles =
  /^(?:[.,!?;:]? |\n?(?:[^\s\\\x60[*_~<\ud800-\udfff]|[\ud800-\udbff][\udc00-\udfff]))/;

// The configured URL tokenizer reads only up to its first punctuation mark.
// Require that mark immediately after the link, with no backpedaled suffix
// in between. Keep the mark in the pending text for the next inline job.
function bareEnds(raw: string, next: Token, grammar?: Grammar): boolean {
  return (
    /^[.,!?;:]? /.test(next.raw) ||
    (!!grammar?.urlBreak &&
      isToken(next, 'text') &&
      grammar.urlBreak.test(next.raw.charAt(0)) &&
      /^https?:\/\//i.test(raw))
  );
}

// Only cut after a non-text token. This preserves delimiter flanking and
// avoids merging with an earlier text token.
function advance(
  token: Prose,
  index: number,
  pending: string,
  head?: Tokens.Text,
  cjk?: boolean,
  grammar?: Grammar,
): OpenInline | undefined {
  const { tokens } = token;
  let offset = 0;
  let cut = 0;
  let known = head?.raw.length ?? 0;
  for (let i = index; i < tokens.length; i++) {
    const span = tokens[i];
    const next = tokens[i + 1];
    if (!span) break;
    if (isToken(span, 'text')) {
      const raw = known ? span.raw.slice(known) : span.raw;
      const limit = firstOpener(raw, cjk, grammar?.doubleTilde);
      const at = span.text === span.raw ? lastWord(raw, limit) : 0;
      if (at) {
        const text = span.raw.slice(0, known + at);
        index = i;
        head = { ...span, raw: text, text };
        cut = offset + at;
      }
      if (limit < raw.length) break;
      offset += raw.length;
      known = 0;
      continue;
    }
    if (isTag(span)) {
      // Once closed, a literal is a complete atom even when another
      // opener follows immediately. A '<' in the payload can still
      // grow into a competing same-name opener with quoted attributes.
      if (span.text.includes('<')) break;
      if (!span.done) {
        if (!next && !span.raw.includes('<', 1)) {
          return {
            kind: 'inline',
            token,
            index,
            pending: pending.slice(cut),
            head,
            cjk,
            grammar,
            literal: { tag: span, held: '' },
          };
        }
        break;
      }
      offset += span.raw.length;
      index = i + 1;
      head = undefined;
      cut = offset;
      continue;
    }
    if (!next || !selfContained(span)) break;
    // A later @domain can absorb an entire underscored emphasis
    // span into the local part of an address, even across punctuation.
    if (/[A-Za-z0-9._+@-]$/.test(span.raw) && /^[A-Za-z0-9._+@-]/.test(next.raw)) break;
    offset += span.raw.length;
    const bare = isToken(span, 'link') && span.autolink;
    if (bare ? bareEnds(span.raw, next, grammar) : settles.test(next.raw)) {
      index = i + 1;
      head = undefined;
      cut = offset;
    } else if (span.type !== 'html') {
      break;
    }
  }
  if (!index && !head) return;
  return { kind: 'inline', token, index, pending: pending.slice(cut), head, cjk, grammar };
}

// Marked joins adjacent text, so a settled start and the text after it are one
// token. A numeric reference also escapes every other '&' in its run of text.
function resume(state: OpenInline, suffix: Token[]): Token[] | undefined {
  const { head } = state;
  const first = suffix[0];
  const merge = head && isToken(first, 'text') && !isPendingTag(first);
  const decoded = merge && first.text !== first.raw;
  if (decoded && head.raw.includes('&')) return;
  // Only the prefix copy is new. Avoid copying it again for concat
  // and keep the argument count bounded for large inline suffixes.
  const tokens = state.token.tokens.slice(0, state.index);
  if (merge) {
    // advance only saves literal heads. Share their joined value so
    // the next advance need not compare two growing strings.
    const raw = head.raw + first.raw;
    tokens.push({ ...head, raw, text: decoded ? head.text + first.text : raw });
  } else if (head) tokens.push(head);
  for (let i = merge ? 1 : 0; i < suffix.length; i++) {
    const token = suffix[i];
    if (token) tokens.push(token);
  }
  return tokens;
}

// A line can also stop after its spaces or after an incomplete delimiter
// run. It is text for now, and the next write checks the entire line start.
const partial = '(?:\\*{0,2}|_{0,2}|\\x60{0,2})$';
const unsafeLine = new RegExp(`[\\r<\\u2028\\u2029]|\\n(?!${textLine}|${partial})`, 'u');
const partialLine = new RegExp(`^\\n${partial}`);

// In a text token each line starts like a block. A bare bullet and the name of an
// HTML block count at the very end already, and an indented line joins as code.
const startsBlock = /\n(?: {4}| *\*$| *<\/?[a-z][a-z0-9-]*$)/i;

function lastLine(text: string): string {
  const lf = text.lastIndexOf('\n');
  return lf < 0 ? '' : text.slice(lf);
}

// A hard break needs text after it, and spaces alone are not text yet.
function pendingBreak(text: string): boolean {
  const line = lastLine(text);
  return !!line && !line.trim() && /(?: {2}|\\)$/.test(text.slice(-line.length - 2, -line.length));
}

// Settle the spans of a multi-line paragraph as well. Its block type stays
// open: a Setext underline or a table row always returns to Marked.
function settleLines(state: OpenInline): OpenInline {
  if (state.proseTail !== undefined) return state;
  const next = advance(
    state.token,
    state.index,
    state.pending,
    state.head,
    state.cjk,
    state.grammar,
  );
  if (!next || next.pending.length === state.pending.length) return state;
  const proseTail = literalTail('', next.pending.replaceAll('\n', ' '));
  return { ...next, lines: true, held: state.held, proseTail };
}

// Marked also drops the white space after a line separator, if it drops that of the first line.
function separated(token: Prose, text: string): boolean {
  return /[\u2028\u2029]/.test(text) && token.raw.startsWith(' ');
}

export function classifyInline(token: Token, grammar?: Grammar): OpenInline | undefined {
  if (!isProse(token)) return;
  const lines = token.raw.includes('\n');
  const first = token.tokens[0];
  if (!startsText.test(token.raw) && !(first && isTag(first))) return;
  // A run of links and images has its own path, which keeps their identity.
  if (hasLinkCursor(token)) return;
  if (lines) {
    if (
      unsafeLine.test(grammar?.tags ? grammar.tags.maskNames(token.text) : token.text) ||
      pendingBreak(token.text) ||
      !dedent(token, `\n${token.raw}`).startsWith(token.text, 1)
    )
      return;
    const proseTail = literalTail('', token.text.replaceAll('\n', ' '));
    return settleLines({
      kind: 'inline',
      lines: true,
      held: token.raw.endsWith('\n'),
      token,
      index: 0,
      pending: token.text,
      proseTail,
      cjk: grammar?.cjk,
      grammar,
    });
  }
  if (token.raw.includes('\r') || separated(token, token.raw)) return;
  return advance(token, 0, token.text, undefined, grammar?.cjk, grammar);
}

// Snapshot producers sometimes emit a complete pair before filling the
// literal body. Keep the same single masked atom and all preceding spans.
// A competing opener, code delimiter or block boundary needs the lexer.
// Keep the marker name fresh as well (see projectTags).
const unsafeBody = /[<\x60\r\n\u2028\u2029[\]|\\]|miq/;

export function editTagBody(
  state: OpenInline,
  source: string,
  input: string,
): OpenInline | undefined {
  const { token } = state;
  if (
    state.lines ||
    state.pending ||
    !isToken(token, 'paragraph') ||
    state.index !== token.tokens.length ||
    token.raw !== token.text
  )
    return;
  const last = token.tokens.at(-1);
  if (!last || !isTag(last) || !last.done) return;
  const close = state.editClose ?? `</${last.name}>`;
  const at = token.raw.length - last.raw.length;
  if (!input.endsWith(close)) return;
  if (!state.editClose && (!last.raw.endsWith(close) || unsafeBody.test(last.text))) return;
  // Earlier literal pairs already occupy separate, fixed markers. Reject
  // any other '<' and any span that could hide or escape a delimiter.
  // Each prior edit checked the same prefix and the new literal body.
  // Appending instead builds a fresh cursor through advance().
  if (!state.editClose && token.raw.indexOf('<') !== at) {
    for (let i = 0; i < state.index - 1; i++) {
      const span = token.tokens[i];
      if (!span) return;
      if (isTag(span)) {
        if (
          !span.done ||
          unsafeBody.test(span.text) ||
          span.raw !== `<${span.name}>${span.text}</${span.name}>`
        )
          return;
      } else if (!isToken(span, 'text') || span.text !== span.raw || unsafeBody.test(span.raw))
        return;
    }
  }

  // Only the single-line tail uses raw offsets. Earlier CRLFs can make
  // its position in the full input differ from the normalized cursor.
  const offset = source.length - token.raw.length;
  const start = source.length - close.length - last.text.length;
  if (input.length - close.length < start || !input.startsWith(source.slice(0, start))) return;
  const text = input.slice(start, -close.length);
  if (unsafeBody.test(text)) return;

  const raw = offset ? detach(input.slice(offset)) : input;
  const tokens = token.tokens.slice();
  tokens[state.index - 1] = {
    ...last,
    raw: raw.slice(at),
    text: offset ? raw.slice(start - offset, -close.length) : text,
  };
  return {
    kind: 'inline',
    token: { ...token, raw, text: raw, tokens },
    index: state.index,
    pending: '',
    cjk: state.cjk,
    grammar: state.grammar,
    editClose: close,
  };
}

// List grammar has already selected a single text job. A completed
// leading link or code span also establishes a stable item opener.
export function classifyItemInline(
  text: string,
  tokens: Token[],
  cjk?: boolean,
): OpenInline | undefined {
  if (/[\r\n\u2028\u2029]/.test(text)) return;
  if (!startsText.test(text)) return;
  const token: Tokens.Paragraph = { type: 'paragraph', raw: text, text, tokens };
  const stable = advance(token, 0, text, undefined, cjk);
  if (stable) return stable;
  // The leading word rules out a thematic break. The list frame is
  // settled even if the first emphasis span is still entirely provisional.
  if (/^\*\*[\p{L}\p{N}]/u.test(text))
    return { kind: 'inline', token, index: 0, pending: text, cjk };
  return;
}

// The scanner has already accepted the opener. While the body
// is literal, only the withheld delimiter prefix and the new write
// can close it. Delegate competing openers and mixed suffixes.
function appendTag(
  state: OpenInline,
  literal: NonNullable<OpenInline['literal']>,
  chunk: string,
): OpenInline | undefined {
  const input = literal.held + chunk;
  const at = input.indexOf('<');
  const previous = literal.tag;
  const held = at < 0 ? '' : input.slice(at);
  let done = false;
  if (held) {
    const close = `</${previous.name.toLowerCase()}>`;
    if (!/^<\/?[a-z0-9_-]*>?$/i.test(held) || !close.startsWith(held.toLowerCase())) return;
    done = held.length === close.length;
  }
  const text = previous.text + (at < 0 ? input : input.slice(0, at));
  const tag = { ...previous, raw: previous.raw + chunk, text, done };
  const raw = state.token.raw + chunk;
  const tokens = state.token.tokens.slice();
  tokens[tokens.length - 1] = tag;
  const token = { ...state.token, raw, text: state.token.text + chunk, tokens };
  if (done)
    return {
      kind: 'inline',
      token,
      index: tokens.length,
      pending: '',
      cjk: state.cjk,
      grammar: state.grammar,
    };
  return { ...state, token, pending: state.pending + chunk, literal: { tag, held } };
}

// Marked checks the character before an opening delimiter run for
// CommonMark rules 9–10, even after an HTML atom reset prevChar. A
// neutral closing tag supplies the same masked punctuation without
// bringing the settled literal (or its possibly long body) back.
function afterTag(
  { token, index, head }: OpenInline,
  pending: string,
  lexInline: (source: string) => Token[],
): Token[] | undefined {
  const before = token.tokens[index - 1];
  if (head || !before || !isTag(before) || !/^[*_~]/.test(pending)) return;
  return lexInline(`</b>${pending}`).slice(1);
}

export function extendInline(
  state: OpenInline,
  chunk: string,
  lexInline: (source: string) => Token[],
): OpenInline | undefined {
  if (/[\r\n]/.test(chunk) || separated(state.token, chunk)) return;
  if (state.literal) {
    const next = appendTag(state, state.literal, chunk);
    if (next) return next;
  }
  const pending = state.pending + chunk;
  const tail =
    afterTag(state, pending, lexInline) ?? simpleSpans(pending, state.cjk) ?? lexInline(pending);
  const raw = state.token.raw + chunk;
  const tokens = resume(state, tail);
  if (!tokens) return;
  return advance(
    { ...state.token, raw, text: state.token.text + chunk, tokens },
    state.index,
    pending,
    state.head,
    state.cjk,
    state.grammar,
  );
}

// This suffix has only literal text and letter-led newlines. A hard
// break consumes all preceding spaces, possibly from earlier writes.
// Never trim the old token in place. It belongs to a published snapshot.
function appendProse(tokens: Token[], last: Tokens.Text, delta: string): Token[] {
  const result = tokens.slice(0, -1);
  // A text token that starts at an unresolved reference has no 'escaped'.
  let shape: Tokens.Text = last;
  const emit = (raw: string) => {
    if (raw) result.push({ ...shape, raw, text: raw });
    shape = { type: 'text', raw: '', text: '', escaped: false };
  };
  let text = last.raw;
  let start = 0;
  for (let lf = delta.indexOf('\n'); lf >= 0; lf = delta.indexOf('\n', start)) {
    text += delta.slice(start, lf);
    if (text.endsWith('  ')) {
      const body = text.trimEnd();
      emit(body);
      result.push({ type: 'br', raw: `${text.slice(body.length)}\n` });
      text = '';
    } else {
      text += '\n';
    }
    start = lf + 1;
  }
  emit(text + delta.slice(start));
  return result;
}

// Marked drops the indentation of every line of a paragraph. In a list item, prose is a text
// token, which keeps an indentation of up to three spaces outside a quote.
function dedent(token: Prose, text: string): string {
  return token.type === 'paragraph' ? text.replace(/\n[ \t]+/g, '\n') : text;
}

// Keep every line available for a future Setext underline or GFM table.
// Only a confirmed, exact blank line closes this block. A single trailing
// LF belongs to raw until we see the first character of the next line.
export function continueParagraph(
  state: OpenInline | Extract<OpenLiteral, { kind: 'plain' }>,
  chunk: string,
  lexInline: (source: string) => Token[],
  grammar?: Grammar,
): OpenInline | { kind: 'closed'; token: Prose; skip: number } | undefined {
  const old = state.token;
  const held = state.kind === 'inline' && !!state.held;
  const input = held ? `\n${chunk}` : chunk;
  const lf = input.indexOf('\n');
  const close = lf >= 0 && input[lf + 1] === '\n';
  if (close && (lf + 2 >= input.length || /\s/.test(input.charAt(lf + 2)))) return;
  const afterLF = !close && input.endsWith('\n');
  const body = close ? input.slice(0, lf) : afterLF ? input.slice(0, -1) : input;
  const line = lastLine(old.text);
  // Without a held LF, a text that ends with one has only the indentation of its last line.
  const delta = line === '\n' ? dedent(old, `\n${body}`).slice(1) : dedent(old, body);
  const started = partialLine.test(line) ? line : '';
  const before = state.kind === 'inline' ? state.pending : old.text;
  const pending = before + delta;
  const mask = (text: string) => grammar?.tags?.maskNames(text) ?? text;
  // A line of spaces ends the paragraph once its own line feed arrives.
  if (
    /\n[ \t]*\n/.test(started + (close ? `${body}\n` : input)) ||
    unsafeLine.test(mask(started + delta)) ||
    (old.type === 'text' && startsBlock.test(line + delta)) ||
    pendingBreak(old.text + delta) ||
    (state.kind === 'inline' && !state.lines && unsafeLine.test(mask(old.text))) ||
    // A name can also be split in the middle of a line, and a line feed
    // completes it.
    mask(close || afterLF ? `${pending}\n` : pending).includes('<')
  )
    return;

  // A blank line ends an unfinished tag, which then is ordinary text.
  if (close && !held && !body)
    return isOpenTag(old.tokens.at(-1)) ? undefined : { kind: 'closed', token: old, skip: lf + 2 };
  const index = state.kind === 'inline' ? state.index : 0;
  const text = old.text + delta;
  const raw = close ? (held ? old.raw.slice(0, -1) : old.raw) + body : old.raw + chunk;
  let tokens = old.tokens;
  const last = tokens.at(-1);
  const prior = state.kind === 'inline' && state.lines ? state.proseTail : literalTail('', before);
  const proseTail =
    prior === undefined ? undefined : literalTail(prior, delta.replaceAll('\n', ' '));
  const head = state.kind === 'inline' ? state.head : undefined;
  if (delta && proseTail !== undefined && isToken(last, 'text')) {
    tokens = appendProse(tokens, last, delta);
  } else if (delta) {
    // Even a letter-led continuation can complete a code span, emphasis,
    // a link or a hard break. Never settle across that uncertain suffix.
    const simple = pending.includes('\n')
      ? pending.includes('  \n')
        ? undefined
        : plainSpans(pending)
      : simpleSpans(pending);
    const suffix =
      (state.kind === 'inline' ? afterTag(state, pending, lexInline) : undefined) ??
      simple ??
      lexInline(pending);
    const joined = state.kind === 'inline' ? resume(state, suffix) : suffix;
    if (!joined) return;
    tokens = joined;
  }
  const token = { ...old, raw, text, tokens };
  if (close)
    return isOpenTag(tokens.at(-1))
      ? undefined
      : { kind: 'closed', token, skip: lf + 2 - Number(held) };
  return settleLines({
    kind: 'inline',
    lines: true,
    held: afterLF,
    token,
    index,
    pending,
    head,
    proseTail,
    cjk: grammar?.cjk,
    grammar,
  });
}
