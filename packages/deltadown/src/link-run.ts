import type { Token, Tokens } from 'marked';
import { detach, type Prose } from './snapshot.js';

// No escapes, title, competing punctuation or nested emphasis. The
// only allowed nesting is a link around an image with a literal label.
const simple =
  /(!?)\[([\p{L}\p{N}]+(?: [\p{L}\p{N}]+)*)\]\((https?:\/\/[a-zA-Z0-9./%?=&_#~-]+)\)/uy;
const destination = /\]\((https?:\/\/[a-zA-Z0-9./%?=&_#~-]+)\)/y;

function readLink(text: string, start: number): Tokens.Link | Tokens.Image | undefined {
  const outer = text.startsWith('[![', start);
  simple.lastIndex = start + Number(outer);
  const match = simple.exec(text);
  if (!match?.[2] || !match[3]) return;
  // Finished links are reused by later writes, so none of them may hold this one's text.
  const label = detach(match[2]);
  const link: Tokens.Link | Tokens.Image = {
    type: match[1] ? 'image' : 'link',
    raw: detach(match[0]),
    text: label,
    title: null,
    href: detach(match[3]),
    tokens: [{ type: 'text', text: label, raw: label, escaped: false }],
  };
  if (!outer) return link;
  destination.lastIndex = simple.lastIndex;
  const target = destination.exec(text);
  if (!target?.[1]) return;
  return {
    type: 'link',
    text: link.raw,
    href: detach(target[1]),
    raw: detach(text.slice(start, destination.lastIndex)),
    title: null,
    tokens: [link],
  };
}

interface Cursor {
  offset: number;
  count: number;
}
const cursors = new WeakMap<Prose, Cursor>();

export function hasLinkCursor(token: Prose): boolean {
  return cursors.has(token);
}

// Each new line starts with a link or image. An interrupting delimiter
// line, other block syntax or inherited definitions require a block pass.
// Keep the separator with an incomplete tail: its text can coalesce.
export function linkRun(
  src: string,
  start: number,
  inline: (text: string) => Token[],
  previous?: Tokens.Paragraph,
): Tokens.Paragraph | undefined {
  const gap = src.indexOf('\n\n', start);
  const raw = src.slice(start, gap < 0 ? src.length : gap);
  const text = raw.endsWith('\n') ? raw.slice(0, -1) : raw;
  const cursor = previous && cursors.get(previous);
  const reuse = previous && cursor && text.startsWith(previous.text.slice(0, cursor.offset));
  const tokens = reuse ? previous.tokens.slice(0, cursor.count) : [];
  let offset = reuse ? cursor.offset : 0;
  let count = tokens.length;
  while (offset < text.length) {
    let pos = offset;
    if (offset) {
      if (text.startsWith(' | ', pos)) pos += 3;
      else if (text[pos] === ' ' || text[pos] === '\n') pos++;
      else return;
    }
    if (text[pos] !== '[' && !text.startsWith('![', pos)) {
      // The chunk can end inside a separator or just before the '['
      // of the next image. Keep all of that text tentative as well.
      if (
        !offset ||
        text.length - offset > 4 ||
        !/^(?: \||(?: |\n| \| )!?)$/.test(text.slice(offset))
      )
        return;
    }
    const link = readLink(text, pos);
    if (!link) {
      if (!offset) return;
      const tail = text.slice(offset);
      // Marked drops the white space behind a line separator, see separated() in inline.ts.
      if (text.includes('\n', pos) || /[<\u2028\u2029]/.test(tail)) return;
      for (const token of inline(tail)) tokens.push(token);
      break;
    }
    if (offset) {
      const space = text.slice(offset, pos);
      tokens.push({ type: 'text', text: space, raw: space, escaped: false });
    }
    tokens.push(link);
    offset = pos + link.raw.length;
    count = tokens.length;
  }
  const block: Tokens.Paragraph = { type: 'paragraph', raw, text, tokens };
  cursors.set(block, { offset, count });
  return block;
}
