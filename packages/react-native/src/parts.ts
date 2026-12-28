import type { ElementView, View as Part } from 'deltadown/view';

const blocks = new Set(
  (
    'blockquote caption dd details div dl dt figcaption figure h1 h2 h3 h4 h5 h6 hr li ol p pre ' +
    'section summary table tbody td tfoot th thead tr ul'
  ).split(' '),
);

/** Whether a part can stand in a line. Native text can only have text and small views inside. */
export function inLine(part: Part): boolean {
  if (part.kind === 'text' || part.kind === 'tag') return true;
  if (part.kind === 'code') return false;
  if (part.kind === 'math') return !part.props.display;
  return !blocks.has(part.name) && part.children.every(inLine);
}

export const isElement = (part: Part): part is ElementView => part.kind === 'element';

export const blank = (part: Part): boolean => part.kind === 'text' && !part.text.trim();

export const plain = (parts: readonly Part[]): string =>
  parts.map((part) => (part.kind === 'text' ? part.text : plain(part.children))).join('');

/** The text of a cell or a link for the application: as it is drawn, but without its format. */
export const label = (parts: readonly Part[]): string =>
  parts
    .map((part) => {
      if (part.kind === 'text') return part.text.replace(/[ \t]*\n[ \t]*/g, ' ');
      if (part.kind === 'element' && part.name === 'br') return '\n';
      if (part.kind === 'element' && part.name === 'img') return String(part.props.alt ?? '');
      return label(part.children);
    })
    .join('');

const sections = new Set(['caption', 'thead', 'tbody', 'tfoot']);

/** Whether parts are the items of a list or the sections of a table, which only it can draw. */
export function belongTo(one: Part, parts: readonly Part[]): one is ElementView {
  if (!isElement(one)) return false;
  const { name } = one;
  if (name !== 'ul' && name !== 'ol' && name !== 'table') return false;
  const shown = parts.filter((part) => !blank(part));
  return shown.every(
    (part) => isElement(part) && (name === 'table' ? sections.has(part.name) : part.name === 'li'),
  );
}

/** Blocks, and the parts between them that share a line. */
export function group(parts: readonly Part[]): (Part | Part[])[] {
  const groups: (Part | Part[])[] = [];
  for (const part of parts) {
    const last = groups.at(-1);
    if (!inLine(part)) groups.push(part);
    else if (Array.isArray(last)) last.push(part);
    else groups.push([part]);
  }
  return groups;
}

/** The items of a list with their markers. */
export function readList(list: ElementView): { item: Part; marker: string }[] {
  const start = Number(list.props.start ?? 1);
  return list.children
    .filter((part) => !blank(part))
    .map((item, i) => ({ item, marker: list.name === 'ol' ? `${String(start + i)}.` : '•' }));
}

/** What is in an item. `checked` is only there for a task. */
export function readItem(item: Part): { checked?: boolean; parts: readonly Part[] } {
  const parts = item.kind === 'text' ? [item] : item.children;
  return readTask(parts) ?? { parts };
}

/** The checkbox of a task is its first part, or the first one of its first paragraph. */
function readTask(parts: readonly Part[]): { checked: boolean; parts: Part[] } | undefined {
  const [first, ...rest] = parts;
  if (first?.kind !== 'element') return undefined;
  if (first.name === 'input') {
    const [next, ...others] = rest;
    const text = next?.kind === 'text' ? { ...next, text: next.text.trimStart() } : next;
    return { checked: first.props.checked === true, parts: text ? [text, ...others] : [] };
  }
  const inside = first.name === 'p' && readTask(first.children);
  return inside
    ? { checked: inside.checked, parts: [{ ...first, children: inside.parts }, ...rest] }
    : undefined;
}
