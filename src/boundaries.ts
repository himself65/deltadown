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
  let cursor = 0;
  let cut = initial;
  let list = false;
  for (let i = 0; i < tokens.length; i++) {
    const t = tokens[i];
    if (!t || !src.startsWith(t.raw, cursor)) break;
    // Inline anchors can suppress URLs in later paragraphs. Keep the
    // containing block in the live suffix until the stream is reset.
    if (t.raw.includes('<') && !['html', 'code', 'def'].includes(t.type)) break;
    cursor += t.raw.length;
    // Marked trims Unicode whitespace from list.raw and can emit it as a
    // separate paragraph. A later item can still make that list loose.
    if (t.type !== 'space' && (!list || t.raw.trim())) list = t.type === 'list';
    if (
      cursor < src.length &&
      src.endsWith('\n\n', cursor) &&
      !(list ? startsContainer : /\s/).test(src.charAt(cursor))
    ) {
      cut = { offset: cursor, index: i + 1 };
    }
  }
  return cut;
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
    if (type !== 'def' || raw.includes('\\')) return false;
    // A later quote can turn a second ">" from the URL into title text.
    if (raw.includes('<') && !/^[^<>]*<[^<>]*>[^<>]*$/.test(raw)) return false;
    if (!src.startsWith('\n\n', end) && !(raw.endsWith('\n') && !/[ \t"'(]/.test(src.charAt(end))))
      return false;
  }
  return true;
}
