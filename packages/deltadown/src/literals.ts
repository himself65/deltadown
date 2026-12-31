import { Lexer, type Token, type Tokens, type TokensList } from 'marked';
import { isProse, isToken, noLinks, type Prose, withLinks } from './snapshot.js';

export type OpenLiteral =
  | { kind: 'heading'; token: Tokens.Heading; last: string; spaces: string }
  | { kind: 'ascii'; token: Prose; last: string }
  | { kind: 'plain'; token: Prose; last: string }
  | { kind: 'html-gap'; token: Tokens.HTML; blank: boolean }
  | { kind: 'html'; token: Tokens.HTML; lookbehind: string; blank: boolean }
  | {
      kind: 'fence';
      token: Tokens.Code;
      identity: { labelsClosed?: boolean };
      delimiter: string;
      run: number;
      /** The body is empty or ends with a line feed. */
      afterLF: boolean;
      /** The final line feed belongs to raw only. */
      held: boolean;
    };

const specials = /[^\p{L}\p{M}\p{N} .,，。！?？、：；’'“”()%–—-]/u;

export function literalLine(text: string): boolean {
  return /^\p{L}/u.test(text) && !specials.test(text) && !/www\./i.test(text);
}

// Stock GFM has only one possible interpretation of these runs of single
// literal lines. Every separator must be an exact pair of newlines. A
// partial delimiter, indent, reference, URL or markup returns to Marked.
export function paragraphs(src: string, afterGap: boolean): TokensList | undefined {
  // Reject common markup before allocating parts. This cheap negative
  // filter is a subset of specials. Each part still needs literalLine.
  if ((!afterGap && !src.includes('\n\n')) || /[\\`*_[~<@:&|#>]/.test(src) || !/^\p{L}/u.test(src))
    return;
  // A verified gap before src also qualifies a single final line.
  const parts = src.split('\n\n');
  const tokens: Token[] = [];
  for (let i = 0; i < parts.length; i++) {
    const text = parts[i];
    if (text === undefined) return;
    if (i) tokens.push({ type: 'space', raw: '\n\n' });
    if (!text && i === parts.length - 1) break;
    if (!literalLine(text)) return;
    tokens.push({
      type: 'paragraph',
      raw: text,
      text,
      tokens: [{ type: 'text', raw: text, text, escaped: false }],
    });
  }
  return withLinks(tokens, noLinks());
}

// One unmatched run remains literal while the appended text contains
// no closer or other GFM syntax. Brackets are excluded because a later
// parenthesis could finish a destination.
const unfinished = /^\p{L}[\p{L}\p{N} ]* (?:\*\*?|~~|\x60)[\p{L}\p{N} ]*$/u;

function trailingRun(text: string, marker: string): number {
  let i = text.length;
  while (i && text[i - 1] === marker) i--;
  return text.length - i;
}

// An open code block leaves out its final line feed, unless a blank line comes before it.
function holdsLF(body: string): boolean {
  return body.length > 1 && body.endsWith('\n') && body[body.length - 2] !== '\n';
}

// A raw HTML block ends at the end tag of any raw element, not only its own.
const rawClose = /<\/(?:script|pre|style|textarea)>/i;
// All but the last character of the longest of these end tags.
const rawLookbehind = '</textarea'.length;

const openingRun = /^(?:~{3,}|\x60{3,})/;

// Match only unindented openers with an entire, unescaped info line.
// A full run in the body might be an indented or extended closing fence.
export function openFence(raw: string): Tokens.Code | undefined {
  const delimiter = openingRun.exec(raw)?.[0];
  if (!delimiter) return;
  const lf = raw.indexOf('\n');
  if (lf < 0 || raw.includes(delimiter, lf + 1)) return;
  const info = raw.slice(delimiter.length, lf);
  if (/[\\\x60]/.test(info)) return;
  const text = raw.slice(lf + 1, holdsLF(raw.slice(lf + 1)) ? -1 : undefined);
  return { type: 'code', raw, lang: info.replace(/^[ \t]+|[ \t]+$/g, ''), text };
}

type OpenFence = Extract<OpenLiteral, { kind: 'fence' }>;

function appendCode(state: OpenFence, chunk: string) {
  const afterLF = chunk.endsWith('\n');
  const blank = chunk.length > 1 ? chunk[chunk.length - 2] === '\n' : state.afterLF;
  const held = afterLF && !blank;
  // Do not slice the joined text: V8 would copy the entire body on every write.
  const text = state.token.text + (state.held ? '\n' : '') + (held ? chunk.slice(0, -1) : chunk);
  return { text, afterLF, held };
}

// A closing line at EOF remains provisional until a complete gap and
// the start of another block arrive. Split runs and ambiguous suffixes
// still go back to Marked.
export function closeFence(state: OpenFence, chunk: string): Tokens.Code | undefined {
  if (state.run && chunk.startsWith(state.delimiter.charAt(0))) return;
  const start = chunk.indexOf(state.delimiter);
  if (start < 0) return;
  const lineStart = start ? chunk[start - 1] === '\n' : state.afterLF;
  if (!lineStart) return;
  const end = start + state.delimiter.length;
  if (chunk.length - end <= 2) {
    const suffix = chunk.slice(end);
    if (suffix && suffix !== '\n' && suffix !== '\n\n') return;
  } else if (!chunk.startsWith('\n\n', end) || /\s/.test(chunk.charAt(end + 2))) return;
  const { text } = start ? appendCode(state, chunk.slice(0, start)) : state.token;
  return { ...state.token, raw: state.token.raw + chunk.slice(0, end), text };
}

// A tilde immediately after an ASCII space can open a deletion,
// but cannot close one. Keep the entire paragraph available if a
// possible closer later appears. Single intraword underscores cannot
// open emphasis, and the alphabet excludes URL and entity syntax.
function asciiTail(last: string, chunk: string): string | undefined {
  if (/[^a-zA-Z0-9 .,/&_~-]/.test(chunk)) return;
  const input = last + chunk;
  if (/www\./i.test(input)) return;
  for (let i = last.length; i < input.length; i++) {
    if (input[i] === '~' && input[i - 1] !== ' ') return;
    if (input[i] === '_' && !/[a-zA-Z0-9]/.test(input.charAt(i - 1))) return;
  }
  return input.slice(-3);
}

export function classifyLiteral(token: Token): OpenLiteral | undefined {
  if (isProse(token) && token.tokens.length === 1) {
    const first = token.tokens[0];
    if (
      isToken(first, 'text') &&
      first.text === token.raw &&
      (literalLine(token.raw) || unfinished.test(token.raw))
    ) {
      return { kind: 'plain', token, last: token.raw.slice(-3) };
    }
    if (/^[a-zA-Z]/.test(token.raw) && isToken(first, 'text') && first.text === token.raw) {
      const last = asciiTail('', token.raw);
      if (last !== undefined) return { kind: 'ascii', token, last };
    }
  }
  if (
    isToken(token, 'heading') &&
    // Versions of Marked differ in whether other white space after the marker is text.
    /^#+[ \t]+\p{L}/u.test(token.raw) &&
    token.raw.endsWith(token.text) &&
    token.tokens.length === 1 &&
    literalLine(token.text)
  ) {
    return { kind: 'heading', token, last: token.raw.slice(-3), spaces: '' };
  }
  if (isToken(token, 'html') && 'pre' in token) {
    // Other HTML blocks can be interrupted by a blank line, or by
    // different terminators.
    if (/^ {0,3}<(?:script|pre|style|textarea)[\s>]/i.test(token.raw)) {
      if (rawClose.test(token.raw)) return;
      return {
        kind: 'html',
        token,
        lookbehind: token.raw.slice(-rawLookbehind),
        blank: /\n[ \t]*$/.test(token.raw),
      };
    }
    // Capture 3 of Marked's GFM rule selects type 6. Probe only
    // the opener. Bare names can still grow, a bare LF is consumed by
    // the opener, and type 7 can stop being a block on this very line.
    const opener = /^ {0,3}<\/?[a-z][a-z0-9-]*(?:[ \t]|\/?>)/i.exec(token.raw)?.[0];
    if (!opener || token.raw !== token.text) return;
    if (!Lexer.rules.block.gfm.html.exec(opener)?.[3]) {
      // A type-7 opener must occupy the entire first line. Marked
      // already recognized this HTML block. The LF fixes the lookahead,
      // provided the tag did not itself consume that LF (e.g. </a\n>).
      const lf = token.raw.indexOf('\n');
      if (lf < 0 || !token.raw.slice(0, lf).includes('>')) return;
    }
    return { kind: 'html-gap', token, blank: /\n[ \t]*$/.test(token.raw) };
  }
  if (isToken(token, 'code')) {
    const delimiter = openingRun.exec(token.raw)?.[0];
    if (!delimiter) return;
    const body = token.raw.indexOf('\n') + 1;
    if (!body) return;
    // A closed token necessarily lost at least the closing delimiter.
    const held = holdsLF(token.raw.slice(body));
    if (token.text.length !== token.raw.length - body - Number(held)) return;
    const run = trailingRun(token.raw, delimiter.charAt(0));
    if (run >= delimiter.length) return;
    const afterLF = token.raw.endsWith('\n');
    return { kind: 'fence', identity: {}, token, delimiter, run, afterLF, held };
  }
  return;
}

// A bare GFM URL can begin up to three characters before this write.
export function literalTail(last: string, chunk: string): string | undefined {
  if (specials.test(chunk) || (chunk.includes('.') && /www\./i.test(last + chunk))) return;
  return chunk.length >= 3 ? chunk.slice(-3) : (last + chunk).slice(-3);
}

export function extendLiteral(state: OpenLiteral, chunk: string): OpenLiteral | undefined {
  if (state.kind === 'plain' || state.kind === 'ascii') {
    const last =
      state.kind === 'ascii' ? asciiTail(state.last, chunk) : literalTail(state.last, chunk);
    if (last === undefined) return;
    const raw = state.token.raw + chunk;
    const first = state.token.tokens[0];
    if (!first) return;
    const text = { ...first, raw, text: raw };
    const token = { ...state.token, raw, text: raw, tokens: [text] };
    return {
      kind: state.kind,
      token,
      last,
    };
  }
  const raw = state.token.raw + chunk;
  if (state.kind === 'heading') {
    const last = literalTail(state.last, chunk);
    if (last === undefined) return;
    // Outer raw owns every space. The visible title does not gain the
    // pending spaces until another literal word follows.
    const body = chunk.trimEnd();
    if (!body)
      return { ...state, last, spaces: state.spaces + chunk, token: { ...state.token, raw } };
    const text = state.token.text + state.spaces + body;
    const token: Tokens.Heading = {
      ...state.token,
      raw,
      text,
      tokens: [{ type: 'text', raw: text, text, escaped: false }],
    };
    return { kind: 'heading', last, spaces: chunk.slice(body.length), token };
  }
  if (state.kind === 'html-gap') {
    // Unlike a type-1 block, an end tag is ordinary content. A blank
    // line can straddle arbitrarily many writes of spaces and tabs.
    const lines = state.blank ? `\n${chunk}` : chunk;
    if (/\n[ \t]*\n/.test(lines)) return;
    return {
      ...state,
      token: { ...state.token, raw, text: raw },
      blank: /\n[ \t]*$/.test(lines),
    };
  }
  if (state.kind === 'html') {
    const joined = state.lookbehind + chunk;
    // Marked can split two trailing blank lines into a separate space
    // token. A single blank line can straddle an arbitrary number of writes.
    const lines = state.blank ? `\n${chunk}` : chunk;
    if (rawClose.test(joined) || /\n[ \t]*\n[ \t]*$/.test(lines)) return;
    return {
      ...state,
      token: { ...state.token, raw, text: raw },
      lookbehind: joined.slice(-rawLookbehind),
      blank: /\n[ \t]*$/.test(lines),
    };
  }
  // A closer needs the entire opening run, even if it is split over
  // several writes. A shorter run in a template literal is ordinary code.
  const { delimiter } = state;
  let run = 0;
  const marker = delimiter.charAt(0);
  if (chunk.includes(marker)) {
    if (chunk.includes(delimiter) || (state.run && chunk.startsWith(delimiter.slice(state.run))))
      return;
    run = trailingRun(chunk, marker);
    if (run === chunk.length) run += state.run;
  }
  const { text, afterLF, held } = appendCode(state, chunk);
  return { ...state, token: { ...state.token, raw, text }, run, afterLF, held };
}
