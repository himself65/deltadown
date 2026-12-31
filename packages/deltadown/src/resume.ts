import type { Links, TokensList } from 'marked';
import { fixedDefinition } from './boundaries.js';
import { isToken, noLinks } from './snapshot.js';

// An edit must preserve both the settled text and the evidence that
// ended it. After a blank gap one non-marker rules out list continuation.
// Otherwise keep the complete opening line and, when present, the next
// complete line: a GFM delimiter can interrupt the paragraph above it.
// A table cut in splitAt requires the LF ending that second line.
export function preservesCut(source: string, tail: string, input: string, list = false): boolean {
  const offset = source.length - tail.length;
  if (source.includes('\r')) return false;
  if (source.endsWith('\n\n', offset)) {
    // After a blank gap the new opener suffices. Exclude > because
    // a type-7 HTML close can span a blank line (e.g. </x followed by >).
    const head = input.charAt(offset);
    if (/[^\s*+\-\d]/.test(head) && (head !== '>' || !source.includes('<')))
      return input.startsWith(source.slice(0, offset));
    // A snapshot may move a temporary closing delimiter. Preserve the
    // exact list opener or a double asterisk followed by a word. The
    // latter cannot become a bullet or a thematic break at this cut.
    const marker = list
      ? /^(?:[-*+]|\d{1,9}[.)]) (?:\*\*)?[\p{L}\p{N}]/u.exec(tail)
      : /^\*\*[\p{L}\p{N}]/u.exec(tail);
    if (marker && input.startsWith(source.slice(0, offset + marker[0].length))) return true;
  }
  const first = tail.indexOf('\n') + 1;
  if (!first) return false;
  const width = tail.indexOf('\n', first) + 1 || first;
  return input.startsWith(source.slice(0, offset + width));
}

// An unescaped '[' at the beginning of the next line cannot start a
// title. Save only leading definitions whose final LF now belongs to
// them. A live definition might still disappear or change its title.
export function definitionRun(tokens: TokensList, src: string, inherited?: Links) {
  let index = 0;
  let offset = 0;
  const links = noLinks();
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
