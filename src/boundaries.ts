import type { TokensList } from 'marked';

interface Boundary {
  /** End of the stable source, in normalized UTF-16 units. */
  offset: number;
  /** Number of stable top-level tokens. */
  index: number;
}

// A boundary between verified top-level tokens. A quote ends at an
// unquoted blank line. A list can still gain another item across the gap.
const initial: Boundary = { offset: 0, index: 0 };
const startsContainer = /^[\s>+*\d-]/;

export function splitAt(tokens: TokensList, src: string): Boundary {
  if (!src.includes('\n\n')) return initial;
  let cursor = 0;
  let index = 0;
  let offset = 0;
  let list = false;
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    // A stable cut requires at least one following source unit. Once
    // this token reaches the end, no later cut can qualify either.
    if (!t || cursor + t.raw.length >= src.length || !src.startsWith(t.raw, cursor)) break;
    // Marked resets raw HTML for each inline job. Only inLink can
    // survive. Its opening tag requires a literal '<a ' (case-insensitive).
    // Keep any possible opener live, including ones nested in containers.
    if (t.raw.includes('<') && /<a/i.test(t.raw) && !['html', 'code', 'def'].includes(t.type))
      break;
    cursor += t.raw.length;
    // Marked trims Unicode whitespace from list.raw and can emit it as a
    // separate paragraph. A later item can still make that list loose.
    if (t.type !== 'space' && (!list || t.raw.trim())) list = t.type === 'list';
    if (src.endsWith('\n\n', cursor) && !(list ? startsContainer : /\s/).test(src.charAt(cursor))) {
      offset = cursor;
      index = i + 1;
    }
  }
  return index ? { offset, index } : initial;
}

// A reference label cannot contain an unescaped opening bracket.
// Require a fresh local opener for every marker in this code token.
// A backslash or an intervening close invalidates the local witness.
function localCodeLabels(raw: string): boolean {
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

// A new ]: can finish a multiline label anywhere in an earlier block.
// A title can absorb even a blank line. Resume only after every marker
// belongs to a stable top-level definition. Backslash-escaped titles
// can change interpretation when a later closing quote arrives.
export function canResume(tokens: TokensList, cut: Boundary, src: string): boolean {
  if (!cut.index || src.lastIndexOf(']:') >= cut.offset) return false;
  let end = 0;
  for (let i = 0; i < cut.index; i++) {
    const token = tokens[i];
    if (!token) return false;
    const { raw, type } = token;
    end += raw.length;
    if (!raw.includes(']:')) continue;
    if (type === 'code' && localCodeLabels(raw)) continue;
    if (type !== 'def' || raw.includes('\\')) return false;
    // A later quote can turn a second ">" from the URL into title text.
    if (raw.includes('<') && !/^[^<>]*<[^<>]*>[^<>]*$/.test(raw)) return false;
    if (src.startsWith('\n\n', end)) continue;
    if (!raw.endsWith('\n')) return false;
    // A second indented definition cannot later become the first
    // definition's title. After indentation, '[' is not a title opener.
    if (/[ \t"'(]/.test(src.charAt(end)) && !/^ {1,3}\[/.test(src.slice(end, end + 4)))
      return false;
  }
  return true;
}
