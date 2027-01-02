import type { Links, Token, Tokens } from 'marked';
import type { Engine } from './engine.js';
import { listSnapshot } from './item-tail.js';
import { isProse, isToken, type Prose } from './snapshot.js';
import { endsInOpenTag } from './tag-tail.js';

export interface OpenItemBody {
  kind: 'item-body';
  token: Tokens.List;
  indent: string;
  spaces: string;
  child?: Engine;
  /** The item has a tab, so a table in it belongs to Marked. */
  tabs: boolean;
  /** A blank line separates two blocks of the item, which makes the list loose. */
  gap: boolean;
  /** What a loose list shows for each text of the child. */
  prose: WeakMap<Prose, Tokens.Paragraph>;
}

// Every line that ends an item in Marked starts to the left of the content
// column, and so does a lazy line. Blank lines can be shorter, but excess
// spaces survive inside a fenced code block.
function project(raw: string, indent: string): string | undefined {
  const lines = raw.split('\n');
  for (let i = 1; i < lines.length; i++) {
    const line = lines[i];
    if (line === undefined || (!line.startsWith(indent) && /[^ ]/.test(line))) return;
    lines[i] = line.slice(indent.length);
  }
  return lines.join('\n');
}

const marker = /^ {0,3}(?:[-*+]|\d{1,9}[.)]) {1,4}(?=\S)/;
// A first line that can still turn into a thematic break, and a possible task.
// Any white space within a line can be the mark of an open task.
const undecided = /^(?:[*_ -]+$|\[(?:$|[\t\fxX\p{Z}](?:$|\](?:$|[ \t]))))/u;

// Marked measures the tabs of a table from the start of the source line, which a child does not
// see. A line of hyphens, pipes and colons can be the delimiter row of a table. Markers and all
// kinds of white space can stand before it.
const delimiterRow = /^(?:[-*+>\d.)]|[^\S\n])*[|:][-:| \t]*$/m;

function hasGap(blocks: Token[]): boolean {
  return blocks.some((block) => block.type === 'space' && /\n.*\n/.test(block.raw));
}

/** Whether the list stays loose, whatever its last item contains. */
function staysLoose({ items }: Tokens.List): boolean {
  return items.slice(0, -1).some((item) => item.raw.endsWith('\n\n') || hasGap(item.tokens));
}

export function classifyItemBody(token: Tokens.List): OpenItemBody | undefined {
  const item = token.items.at(-1);
  if (!item || undecided.test(item.text) || !token.raw.endsWith(item.raw)) return;
  // An anchor stays open across items. A checkbox is removed from the last
  // text of the list that looks like a task, whichever item that is in.
  if (/<a|\[[\t\fx\p{Z}]\]/iu.test(token.raw.slice(0, -item.raw.length))) return;
  const width = marker.exec(item.raw)?.[0].length;
  if (!width) return;
  const indent = ' '.repeat(width);
  if (project(item.raw.slice(width), indent) !== item.text) return;
  const tabs = item.raw.includes('\t');
  if (tabs && delimiterRow.test(item.raw)) return;
  const gap = hasGap(item.tokens);
  return { kind: 'item-body', token, indent, spaces: '', tabs, gap, prose: new WeakMap() };
}

// Before it looks at the whole list, Marked reads the prose of an item as text.
function demote(blocks: Token[], prose: OpenItemBody['prose']): Token[] {
  return blocks.map((block) => {
    if (!isToken(block, 'paragraph')) return block;
    const text: Prose = { ...block, type: 'text' };
    prose.set(text, block);
    return text;
  });
}

// A loose list shows every text of its items as a paragraph.
function promote(blocks: Token[], prose: OpenItemBody['prose']): Token[] {
  return blocks.map((block) => {
    if (!isProse(block) || block.type === 'paragraph') return block;
    const known = prose.get(block);
    if (known) return known;
    const paragraph: Tokens.Paragraph = { ...block, type: 'paragraph' };
    prose.set(block, paragraph);
    return paragraph;
  });
}

export function extendItemBody(
  state: OpenItemBody,
  chunk: string,
  links: Links,
  create: (text: string, blocks: Token[]) => Engine,
) {
  if (/[\t\r]/.test(chunk)) return;
  let { token, child } = state;
  const item = token.items.at(-1);
  if (!item) return;
  // The outer lexer owns the entire trailing gap until a non-space
  // arrives. Dedenting the gap any earlier loses the real indentation.
  // Marked also trims other white space, but then reads it as a paragraph.
  const delta = state.spaces + chunk;
  const raw = delta.trimEnd();
  const spaces = delta.slice(raw.length);
  if (/[^ \n]/.test(spaces)) return;
  let { tokens } = item;
  if (raw) {
    const body = project(raw, state.indent);
    if (body === undefined) return;
    if (state.tabs && delimiterRow.test(item.raw.slice(item.raw.lastIndexOf('\n') + 1) + raw))
      return;
    child ??= create(item.text, token.loose ? demote(tokens, state.prose) : tokens.slice());
    // The caller has already checked for definitions.
    const blocks = child.write(body);
    // The first gap of a list also changes the other items. It can close again
    // when the block after it joins the nested list before it.
    const gap = hasGap(blocks);
    if (gap !== state.gap && !staysLoose(token)) return;
    state = { ...state, gap };
    tokens = token.loose ? promote(blocks, state.prose) : blocks.slice();
    const items = token.items.slice();
    items[items.length - 1] = { ...item, raw: item.raw + raw, text: item.text + body, tokens };
    token = { ...token, raw: token.raw + raw, items };
  }
  // The child has not seen the gap, whose first line feed ends an unfinished
  // tag in a heading or a cell, and whose second one does so in prose.
  if (spaces.includes('\n') && endsInOpenTag(tokens)) return;
  return listSnapshot({ ...state, token, spaces, child }, links);
}
