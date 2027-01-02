import type { Token, TokensList } from 'marked';
import { isToken } from './snapshot.js';

interface Boundary {
  /** End of the stable source, in normalized UTF-16 units. */
  offset: number;
  /** Number of stable top-level tokens. */
  index: number;
}

// A boundary between verified top-level tokens. A quote ends at an
// unquoted blank line. A list can still gain another item across the gap.
const initial: Boundary = { offset: 0, index: 0 };
// After a blank line only indented text or another item continues a list.
// A number can still grow into its marker, and the rule "- - -" becomes
// an item as soon as text follows it.
const continuesList = /^(?:\s|[*+-](?:\s|$)|\d{1,9}(?:$|[.)](?:\s|$)))/;

// The first line of a block that also ends the paragraph, list or table
// above it. The paragraph and Setext rules stop at each of these lines, so
// no later text can move this boundary. The Setext rule runs over a bullet
// followed by a tab. "- |" can still grow into a table's delimiter row, and
// "- -" into a thematic break or back into an item of the list above.
const opensBlock =
  / {0,3}(?:#{1,6}[ \t\n]|\x60{3,}[^\x60\n]*\n|~{3}[^\n]*\n|(?:[*+-]|1[.)]) +[*_]{0,3}[^\s|:*_=-])/y;
// A line separator turns a heading back into prose, which joins the prose above
// it, so wait there for the end of the line.
const opensHeading = / {0,3}#{1,6}[ \t\n]/y;
const completeHeading = / {0,3}#{1,6}(?:[ \t].*)?\n/y;
// Any other number ends an item too, but continues a paragraph or a table.
// Marked can still split "a\n2. b\n-" there, until the last line is complete.
const opensNumber = / {0,3}\d{1,9}[.)] +[^\s]/y;
// A header row and its complete delimiter row, which includes a pipe.
// Some headers only continue the paragraph above because they cannot interrupt
// it. Parsed alone, they start a definition, HTML, code or a list instead.
const opensTable =
  /(?! {4}| {0,3}(?:[\t[<]|(?:[*+-]|\d{1,9}[.)])[ \t]))[^\n]+\n {0,3}\|?(?:[:\- ]*\|)+[:\- ]*\n/y;

// An underline below such a block cannot take in the prose above it, because the Setext rule stops
// at a blank line in the block, or at its first line: a quote, an item or HTML of types 1 to 5.
// White space alone is not enough. It can be the end of the last line of a list.
const closesProse =
  /\n[ \t]*\n|^ {0,3}(?:>|(?:[*+-]|0{0,8}1[.)])[ \t]+[^ \t\n]|<(?:\?|!(?:--|[a-zA-Z]|\[CDATA\[)|(?:script|pre|style|textarea)[\s>]))[^\n]*\n/;

function starts(rule: RegExp, src: string, at: number): boolean {
  rule.lastIndex = at;
  return rule.test(src);
}

// Link and image labels restore the incoming state. Their children do
// not determine the state of the next job. Lazy blockquotes can enqueue
// jobs no longer visible in the final tree, so keep those blocks live.
function opensAnchor(token: Token): boolean {
  let open = false;
  function visit(node: Token): boolean {
    if (isToken(node, 'blockquote')) return true;
    if (isToken(node, 'link') || isToken(node, 'image')) return false;
    if (isToken(node, 'html')) {
      if (!node.block && 'inLink' in node) open = node.inLink;
    } else if (isToken(node, 'list')) {
      return node.items.some(visit);
    } else if (isToken(node, 'table')) {
      const uncertain = (cell: { tokens: Token[] }) => cell.tokens.some(visit);
      return node.header.some(uncertain) || node.rows.some((row) => row.some(uncertain));
    } else if ('tokens' in node && node.tokens) return node.tokens.some(visit);
    return false;
  }
  return visit(token) || open;
}

// Only spaces and container markers can precede the [ of a definition.
const beforeLabel = /^[\s>*+\-\d.)]*$/;

// A bare destination followed on this line by whitespace and a
// word can never acquire a valid title. Bound the lookahead so a
// dense sequence of markers cannot rescan the rest of the line.
const deadDestination = /^ *[^<\s]\S* +[a-zA-Z]/;

/** Whether the ]: at this index can end a definition label. A label holds no unescaped bracket. */
export function endsLabel(src: string, at: number): boolean {
  if (deadDestination.test(src.slice(at + 2, at + 2 + 128))) return false;
  let i = at - 1;
  while (i >= 0 && src[i] !== '[' && src[i] !== ']') i--;
  if (i < 0 || src[i - 1] === '\\' || src[at - 1] === '\\') return true;
  if (src[i] === ']') return false;
  return beforeLabel.test(src.slice(src.lastIndexOf('\n', i) + 1, i));
}

function lastLabelEnd(src: string): number {
  for (let at = src.lastIndexOf(']:'); at >= 0; at = at ? src.lastIndexOf(']:', at - 1) : -1)
    if (endsLabel(src, at)) return at;
  return -1;
}

// A list can be interrupted by a different marker with no blank
// line. Require two actual top-level lists. A bare next marker can
// still become lazy text, and a run of dashes can become a rule.
function separateLists(tokens: TokensList, stable: number, i: number, src: string, cursor: number) {
  const next = tokens[i + 1];
  if (!isToken(next, 'list') || src[cursor - 1] !== '\n') return false;
  // An unsettled paragraph can absorb the preceding list if a
  // tentative GFM table delimiter stops interrupting that paragraph.
  const before = tokens[stable];
  if (!isToken(before, 'list') || before.ordered === next.ordered) return false;
  if (i !== stable) {
    const gap = tokens[i];
    if (i !== stable + 1 || !isToken(gap, 'space') || !/^[ \n]+$/.test(gap.raw)) return false;
  }
  return next.ordered
    ? /^ {0,3}\d{1,9}[.)] +\S/.test(src.slice(cursor))
    : /^ {0,3}[-*+] +[^\s*_-]/.test(src.slice(cursor));
}

export function splitAt(tokens: TokensList, src: string): Boundary {
  if (tokens.length < 2 || !src.includes('\n')) return initial;
  let cursor = 0;
  let index = 0;
  let offset = 0;
  let list = false;
  let above = '';
  // Paragraphs since the last boundary, or texts in an item, with no block below that closes them.
  // One of them can end at a line that its Setext rule passes over: with "===" below,
  // "a\n2. b|c\n-|-|-\n3) d\n" is one heading.
  let prose = 0;
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    // A stable cut requires at least one following source unit. Once
    // this token reaches the end, no later cut can qualify either.
    if (!t || cursor + t.raw.length >= src.length || !src.startsWith(t.raw, cursor)) break;
    // Marked resets raw HTML for each inline job. Only inLink can
    // survive. Its opening tag requires a literal '<a ' (case-insensitive),
    // and every inline tag records the state it leaves behind.
    if (t.raw.includes('<') && /<a/i.test(t.raw) && opensAnchor(t)) break;
    cursor += t.raw.length;
    // Marked trims Unicode whitespace from list.raw and can emit it as a
    // separate paragraph. A later item can still make that list loose.
    if (t.type !== 'space') {
      const blank = !t.raw.trim();
      if (!list || !blank) list = t.type === 'list';
      above = blank ? '' : t.type;
    }
    if (t.type === 'paragraph' || t.type === 'text') prose++;
    else if (prose && (t.type === 'hr' || closesProse.test(t.raw))) prose = 0;
    if (src[cursor - 1] !== '\n') continue;
    // A single LF belongs to the block only after the first non-space unit
    // of the next line arrives. Blank gaps use a space token.
    const solid =
      t.raw.endsWith('\n') &&
      (t.type === 'hr' ||
        (t.type === 'heading' && /^ {0,3}#{1,6}(?=\s)/.test(t.raw)) ||
        (isToken(t, 'code') && !t.codeBlockStyle));
    if (
      (list && separateLists(tokens, index, i, src, cursor)) ||
      ((solid || src.endsWith('\n\n', cursor)) &&
        !(list
          ? continuesList.test(src.slice(cursor, cursor + 12))
          : /\s/.test(src.charAt(cursor)))) ||
      (/^(?:list|table|heading|hr|code)$/.test(above) && starts(opensBlock, src, cursor)) ||
      (/^(?:paragraph|text)$/.test(above) &&
        starts(opensBlock, src, cursor) &&
        (!starts(opensHeading, src, cursor) || starts(completeHeading, src, cursor))) ||
      (prose === 0 && above === 'list' && starts(opensNumber, src, cursor)) ||
      (prose < 2 &&
        above === 'paragraph' &&
        tokens[i + 1]?.type === 'table' &&
        starts(opensTable, src, cursor))
    ) {
      offset = cursor;
      index = i + 1;
      prose = 0;
    }
  }
  return index ? { offset, index } : initial;
}

// A reference label cannot contain an unescaped opening bracket.
// Require a fresh local opener for every marker in this region.
// A backslash or an intervening close invalidates the local witness.
export function localMarkers(raw: string): boolean {
  let local = false;
  for (let i = 0; i < raw.length; i++) {
    const c = raw[i];
    if (c === '[') local = raw[i - 1] !== '\\';
    else if (c === '\\') local = false;
    else if (c === ']') {
      if (!local && raw[i + 1] === ':') return false;
      local = false;
    }
  }
  return true;
}

function markers(text: string): number {
  let count = 0;
  for (let i = text.indexOf(']:'); i >= 0; i = text.indexOf(']:', i + 2)) count++;
  return count;
}

// Lists strip indentation but preserve bracket pairs. Restrict this
// proof of ownership to list paths and the body of complete opener lines.
function fencedMarkers(token: Token): number {
  if (isToken(token, 'code') && !token.codeBlockStyle) {
    const lf = token.raw.indexOf('\n');
    return lf >= 0 && token.raw.indexOf(']:') > lf ? markers(token.raw) : 0;
  }
  if (!isToken(token, 'list')) return 0;
  let count = 0;
  for (const item of token.items) {
    for (const child of item.tokens) count += fencedMarkers(child);
  }
  return count;
}

// Escaped quotes and a second '>' in an angle destination can change
// which text belongs to a definition when a later title closes.
export function fixedDefinition(raw: string): boolean {
  return !raw.includes('\\') && (!raw.includes('<') || /^[^<>]*<[^<>]*>[^<>]*$/.test(raw));
}

// A new ]: can finish a multiline label anywhere in an earlier block.
// A title can absorb even a blank line. Resume only after every marker
// belongs to a stable definition or proven code body. Backslash-escaped titles
// can change interpretation when a later closing quote arrives.
export function canResume(tokens: TokensList, cut: Boundary, src: string): boolean {
  if (!cut.index || lastLabelEnd(src) >= cut.offset) return false;
  let end = 0;
  for (let i = 0; i < cut.index; i++) {
    const token = tokens[i];
    if (!token) return false;
    const { raw, type } = token;
    end += raw.length;
    if (!raw.includes(']:')) continue;
    if (type === 'code' && localMarkers(raw)) continue;
    if (type === 'list' && localMarkers(raw) && fencedMarkers(token) === markers(raw)) continue;
    if (type !== 'def') {
      const start = end - raw.length;
      let at = src.indexOf(']:', start);
      while (at >= 0 && at < end && !endsLabel(src, at)) at = src.indexOf(']:', at + 1);
      if (at < 0 || at >= end) continue;
      return false;
    }
    if (!fixedDefinition(raw)) return false;
    if (src.startsWith('\n\n', end)) continue;
    if (!raw.endsWith('\n')) return false;
    // A second indented definition cannot later become the first
    // definition's title. After indentation, '[' is not a title opener.
    if (/[ \t"'(]/.test(src.charAt(end)) && !/^ {1,3}\[/.test(src.slice(end, end + 4)))
      return false;
  }
  return true;
}
