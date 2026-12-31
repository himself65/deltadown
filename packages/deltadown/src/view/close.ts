import type { MarkedToken, Token, Tokens } from 'marked';
import { isFootnote, isMath, isPendingTag, type MarkdownOptions } from '../index.js';
import { openHeader, raw, text } from './header.js';
import type { ReadPending } from './pending.js';

// The end of an unfinished text is shown the way it will look when the rest has arrived.
//
// First, `ready` leaves out the last marks while the next character still decides what they are:
// `-` starts a list item or underlines a heading, `**` opens or closes. Then `closeOpen` closes
// what is open. Marked has already matched every complete pair, so a mark that is still text, at
// the end of the last block, is an open one. Neither step looks at the finished part of the text.

/** How much of the text can be read already. */
export function ready(text: string, { math, footnotes }: MarkdownOptions = {}): number {
  const start = text.lastIndexOf('\n') + 1;
  const line = text.slice(start);
  if (onlyMarks.test(line) || openFence.test(line)) return start;
  // `1. One\n2`: the number of the next item, not a word of this one.
  const [, indent, digits] = /^([\s>]*)(\d{1,9})$/.exec(line) ?? [];
  if (digits) {
    const items = text.matchAll(new RegExp(`^${String(indent)}(\\d{1,9})[.)] `, 'gm'));
    const last = [...items].at(-1)?.[1];
    if (last && String(Number(last) + 1).startsWith(digits)) return start;
  }
  if (footnotes) {
    // `[^1` in the text, and `[^1]` at the start of a line, where a note can follow.
    const label = /^\[\^[^\s[\]]{0,64}\]?$/.exec(line) ?? /\[(?:\^[^\s[\]]{0,64})?$/.exec(line);
    if (label) return start + label.index;
  }
  if (text.endsWith('</')) return text.length - 2;
  const marks = math ? '*_~`[<\\$' : '*_~`[<\\';
  let end = text.length;
  while (end > start && marks.includes(text.charAt(end - 1))) end--;
  return text.length - end > 3 ? text.length : end;
}

/** Whether the marks that `ready` left out end the code or the formula before them. */
export function ends(tokens: Token[], left: string): boolean {
  const last = tokens.at(-1);
  if (!last) return false;
  if (isMath(last)) {
    const mark = left.replace(/^[\s>]+/, '');
    return !last.done && (mark === '$$' || mark === '$') && opening.exec(last.raw)?.[0] === mark;
  }
  if (last.type === 'code') {
    const fence = openedBy.exec(last.raw)?.[1];
    const mark = left.replace(/^[\s>]+/, '').trimEnd();
    return !!fence && mark.startsWith(fence) && !mark.replaceAll(fence.charAt(0), '');
  }
  const inside = last.type === 'list' ? (last as Tokens.List).items.at(-1) : last;
  return ends((inside as { tokens?: Token[] }).tokens ?? [], left);
}
const opening = /\$+/;
const openedBy = /^ {0,3}(`{3,}|~{3,})/;

// Bullets, numbers, fences, rules, the second line of a table, the box of a task.
const onlyMarks = /^(?:[\s>#*+_=|:~`-]|\d{1,9}[.)])*(?:\[(?:[ x]\]?\s*)?)?$/i;
// The language of a code block is known at the end of the line.
const openFence = /^[\s>*+\d.)-]*(?:`{3,}|~{3,})[^`]*$/;

/**
 * Closes what is open in the last block. All other tokens stay the same objects. With `pending`, a
 * tag that is still arriving becomes the token that it returns. Without it, the tag is hidden.
 */
export function closeOpen(tokens: Token[], cjk = false, pending?: ReadPending): Token[] {
  const end = tokens.at(-1);
  if (!end) return tokens;
  if (isFootnote(end)) {
    const next = withTokens(end, closeOpen(end.tokens, cjk, pending));
    return next === end ? tokens : [...tokens.slice(0, -1), next];
  }
  const last = end as MarkedToken;
  let shown: Token = last;
  switch (last.type) {
    case 'paragraph': {
      const table = openTable(last, cjk, pending);
      if (table) return [...tokens.slice(0, -1), ...table];
      shown = withTokens(last, closeInline(last.tokens, cjk, pending));
      break;
    }
    case 'heading':
      shown = withTokens(last, closeInline(last.tokens, cjk, pending));
      break;
    case 'text': {
      const table = openTable(last, cjk, pending);
      if (table) return [...tokens.slice(0, -1), ...table];
      if (last.tokens) {
        const tokens = closeInline(last.tokens, cjk, pending);
        if (tokens !== last.tokens) shown = { ...last, tokens };
      }
      break;
    }
    case 'blockquote':
      shown = withTokens(last, closeOpen(last.tokens, cjk, pending));
      break;
    case 'list': {
      const item = last.items.at(-1);
      const next = item && withTokens(item, closeOpen(item.tokens, cjk, pending));
      if (next && next !== item) shown = { ...last, items: [...last.items.slice(0, -1), next] };
      break;
    }
    case 'table': {
      // A pipe ends the cell before it.
      if (last.raw.endsWith('\n') || last.raw.trimEnd().endsWith('|')) break;
      const row = last.rows.at(-1);
      const at = row?.findLastIndex((cell) => cell.text) ?? -1;
      const cell = row?.[at];
      if (!row || !cell) break;
      const next = withTokens(cell, closeInline(cell.tokens, cjk, pending));
      if (next === cell) break;
      const cells = row.map((cell, i) => (i === at ? next : cell));
      shown = { ...last, rows: [...last.rows.slice(0, -1), cells] };
      break;
    }
  }
  return shown === last ? tokens : [...tokens.slice(0, -1), shown];
}

/** A line that starts with a pipe is the header of a table until the next line says otherwise. */
function openTable(
  block: Tokens.Paragraph | Tokens.Text,
  cjk: boolean,
  pending?: ReadPending,
): Token[] | undefined {
  const header = openHeader(block);
  if (!header) return;
  const { before, cells, open } = header;
  const table: Tokens.Table = {
    type: 'table',
    raw: block.raw.slice(block.raw.replace(/\n$/, '').lastIndexOf('\n') + 1),
    align: cells.map(() => null),
    header: cells.map((cell, i) => {
      const tokens = open && i === cells.length - 1 ? closeInline(cell, cjk, pending) : cell;
      return { text: raw(cell), tokens, header: true, align: null };
    }),
    rows: [],
  };
  if (!before.length) return [table];
  const source = raw(before);
  return [{ ...block, raw: `${source}\n`, text: source, tokens: before }, table];
}

const withTokens = <T extends { tokens: Token[] }>(token: T, tokens: Token[]): T =>
  tokens === token.tokens ? token : { ...token, tokens };

const word = /[\p{L}\p{N}_]/u;
const han =
  /[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Hangul}\u3000-\u303f\uff00-\uffef]/u;
// <br, <b class="x, </b, <https://exa
const partialTag =
  /^<(?:\/?[a-z][\w-]*(?:\s+[\w:-]+="[^"]*")*\s*(?:[\w:-]+(?:="?[^"]*)?)?\/?|https?:\S*)$/i;
// <!, <!-- a, <!DOCTYPE a, <![CDATA[a. After any other character `<!` is only text.
const partialDeclaration =
  /^<!(?:-?|--[\s\S]*|[a-zA-Z]+(?:\s[^>]*)?|\[(?:C(?:D(?:A(?:T(?:A(?:\[[\s\S]*)?)?)?)?)?)?)$/;
// ](https://exa, ](https://example.com "Ti
const partialAddress = /^\]\(\S*(?:\s+(?:"[^"]*"?|'[^']*'?)?)?$/;

/** Finds the first open mark and closes it at the end. */
function closeInline(tokens: Token[], cjk: boolean, pending?: ReadPending): Token[] {
  // Keep the cursor local to this call. A failed exec resets it before
  // the next token, and nested marks have their own cursor.
  const marks = /(`+)|\*+|_+|~~|!?\[(?!\^)|</g;
  for (let i = 0; i < tokens.length; i++) {
    const token = tokens[i];
    if (!token) continue;
    if (isPendingTag(token)) {
      const tag = pending?.(token);
      return tag ? [...tokens.slice(0, i), tag] : tokens;
    }
    if (token.type !== 'text') continue;
    const source = (token as Tokens.Text).text;
    for (let hit = marks.exec(source); hit; hit = marks.exec(source)) {
      const { 0: mark, 1: tick, index } = hit;
      const end = index + mark.length;
      const before = index ? source.charAt(index - 1) : (tokens[i - 1]?.raw.at(-1) ?? '');
      const after = source.charAt(end) || (tokens[i + 1]?.raw.charAt(0) ?? '');
      const head = () => [...tokens.slice(0, i), ...(index ? [text(source.slice(0, index))] : [])];
      const rest = () => [
        ...(source[end] ? [text(source.slice(end))] : []),
        ...tokens.slice(i + 1),
      ];

      if (mark === '<') {
        if (!/[a-z/!]/i.test(after)) continue;
        const tag = mark + raw(rest());
        if (partialTag.test(tag) || partialDeclaration.test(tag)) return head();
      } else if (mark.endsWith('[')) {
        const label = openLabel(rest());
        if (!label || /\w/.test(before)) continue;
        const tokens = closeInline(label, cjk, pending);
        if (mark === '[') return [...head(), ...tokens];
        const alt = raw(label);
        return [...head(), { type: 'image', raw: alt, href: '', title: null, text: alt, tokens }];
      } else if (!after || /\s/.test(after)) {
        // Marks before a space close something, or are signs like the * in 2 * 3.
      } else if (tick) {
        const code = raw(rest());
        return [...head(), { type: 'codespan', raw: mark + code, text: code }];
      } else if (canOpen(mark, before, after, cjk)) {
        return [...head(), emphasis(mark, rest(), cjk, pending)];
      }
    }
  }
  return tokens;
}

function canOpen(mark: string, before: string, after: string, cjk: boolean): boolean {
  if (mark.length > 3) return false;
  if (!word.test(before)) return true;
  // snake_case and 2*3 are words. 中文**重点 is not one.
  if (mark.startsWith('_') || (/\w/.test(before) && /\w/.test(after))) return false;
  return word.test(after) || (cjk && han.test(before + after));
}

function emphasis(mark: string, rest: Token[], cjk: boolean, pending?: ReadPending): Token {
  const source = { raw: mark + raw(rest), text: raw(rest) };
  let tokens = closeInline(rest, cjk, pending);
  if (mark === '~~') return { type: 'del', ...source, tokens };
  if (mark.length === 1) return { type: 'em', ...source, tokens };
  if (mark.length === 3) tokens = [{ type: 'strong', ...source, tokens }];
  return { type: mark.length === 3 ? 'em' : 'strong', ...source, tokens };
}

/** The text of a link that has no complete address yet. Undefined if the brackets are only text. */
function openLabel(rest: Token[]): Token[] | undefined {
  const i = rest.findIndex(
    (token) =>
      token.type === 'text' && !isPendingTag(token) && (token as Tokens.Text).text.includes(']'),
  );
  if (i < 0) return rest;
  const { text: source } = rest[i] as Tokens.Text;
  const at = source.indexOf(']');
  if (!partialAddress.test(source.slice(at) + raw(rest.slice(i + 1)))) return;
  return [...rest.slice(0, i), ...(at ? [text(source.slice(0, at))] : [])];
}
