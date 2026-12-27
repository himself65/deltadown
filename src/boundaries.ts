import type { Links, Token, TokensList } from 'marked';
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
// A line separator turns a heading back into prose. That joins a text token above
// it, but not a paragraph, so wait there for the end of the line.
const opensHeading = / {0,3}#{1,6}[ \t\n]/y;
const completeHeading = / {0,3}#{1,6}(?:[ \t].*)?\n/y;
// Any other number ends an item too, but continues a paragraph or a table.
// Marked can still split "a\n2. b\n-" there, until the last line is complete.
const opensNumber = / {0,3}\d{1,9}[.)] +[^\s]/y;
// A header row and its complete delimiter row, which includes a pipe.
// A header beginning with [ can become a multiline definition when
// parsed alone, even though it continues the preceding paragraph.
const opensTable = /(?! {0,3}\[)[^\n]+\n {0,3}\|?(?:[:\- ]*\|)+[:\- ]*\n/y;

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
      (/^(?:paragraph|list|table|heading|hr|code)$/.test(above) &&
        starts(opensBlock, src, cursor)) ||
      (above === 'text' &&
        starts(opensBlock, src, cursor) &&
        (!starts(opensHeading, src, cursor) || starts(completeHeading, src, cursor))) ||
      (list && above === 'list' && starts(opensNumber, src, cursor)) ||
      (above === 'paragraph' && tokens[i + 1]?.type === 'table' && starts(opensTable, src, cursor))
    ) {
      offset = cursor;
      index = i + 1;
    }
  }
  return index ? { offset, index } : initial;
}

// A line without a marker that continues a quote, possibly in a nested list.
const lazyLine = /\n(?! {0,3}>)/;

// Whether Marked has left the block mode in which an item starts, at this index. A
// nested list ends it. So does a list in a quote if a lazy line continues it, which
// the tokens do not show.
export function leavesItem(tokens: TokensList, index: number): boolean | undefined {
  const at = tokens.findIndex(
    (token) => token.type === 'list' || (token.type === 'blockquote' && lazyLine.test(token.raw)),
  );
  if (at < 0 || at >= index) return false;
  return tokens[at]?.type === 'list' || undefined;
}

// An edit must preserve both the settled text and the evidence that
// ended it. After a blank gap one non-marker rules out list continuation.
// Otherwise keep the complete opening line and, when present, the next
// complete line: a GFM delimiter can interrupt the paragraph above it.
// A table cut in splitAt requires the LF ending that second line.
export function preservesCut(source: string, tail: string, input: string): boolean {
  const offset = source.length - tail.length;
  if (source.includes('\r')) return false;
  // After a blank gap the *new* opener suffices. Exclude > because
  // a type-7 HTML close can span a blank line (e.g. </x followed by >).
  const head = input.charAt(offset);
  if (
    source.endsWith('\n\n', offset) &&
    /[^\s*+\-\d]/.test(head) &&
    (head !== '>' || !source.includes('<'))
  )
    return input.startsWith(source.slice(0, offset));
  const first = tail.indexOf('\n') + 1;
  if (!first) return false;
  const width = tail.indexOf('\n', first) + 1 || first;
  return input.startsWith(source.slice(0, offset + width));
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
function fixedDefinition(raw: string): boolean {
  return !raw.includes('\\') && (!raw.includes('<') || /^[^<>]*<[^<>]*>[^<>]*$/.test(raw));
}

// An unescaped '[' at the beginning of the next line cannot start a
// title. Save only leading definitions whose final LF now belongs to
// them. A live definition might still disappear or change its title.
export function definitionRun(tokens: TokensList, src: string, inherited?: Links) {
  let index = 0;
  let offset = 0;
  const links: Links = Object.create(null);
  for (const token of tokens) {
    if (!isToken(token, 'def')) break;
    const { raw, tag, href, title } = token;
    const end = offset + raw.length;
    if (
      !raw.endsWith('\n') ||
      !/^ {0,3}\[/.test(src.slice(end, end + 4)) ||
      !src.startsWith(raw, offset) ||
      !fixedDefinition(raw)
    )
      break;
    // Use Marked's normalized tag. Only the first definition wins.
    if (!index && inherited) Object.assign(links, inherited);
    if (!Object.hasOwn(links, tag)) links[tag] = { href, title };
    offset = end;
    index++;
  }
  if (index) return { index, offset, links };
  return;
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
