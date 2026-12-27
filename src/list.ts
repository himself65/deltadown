import type { Links, Tokens, TokensList } from 'marked';
import { localMarkers } from './boundaries.js';
import { literalLine, literalTail } from './literals.js';
import { detach, isToken, withLinks } from './snapshot.js';

export interface OpenList {
  kind: 'list';
  token: Tokens.List;
  last: string;
  spaces: string;
}

const startsItem = /^ {0,3}(?:[-*+]|\d{1,9}[.)]) +\p{L}/u;

// A tight list can end in a literal item several levels down. Its body
// must be one physical line, with no checkbox or lazy continuation.
function endsInProse(list: Tokens.List): boolean {
  const item = list.items.at(-1);
  const block = item?.tokens.at(-1);
  if (!item || list.loose || item.task) return false;
  if (isToken(block, 'list')) return endsInProse(block);
  if (!isToken(block, 'text') || item.tokens.length !== 1 || block.tokens?.length !== 1)
    return false;
  const text = block.tokens[0];
  return (
    isToken(text, 'text') &&
    text.raw === item.text &&
    text.text === item.text &&
    item.raw.endsWith(item.text) &&
    startsItem.test(item.raw) &&
    literalLine(item.text)
  );
}

// Copy just the ancestor path. All the other items, including their
// token arrays, belong to previous immutable snapshots.
function appendToList(list: Tokens.List, chunk: string): Tokens.List {
  const items = list.items.slice();
  const item = items.at(-1);
  const block = item?.tokens.at(-1);
  if (!item || !block) throw new Error('Expected an open list item');
  const text = item.text + chunk;
  const last = { ...item, raw: item.raw + chunk, text };
  if (isToken(block, 'list')) {
    last.tokens = item.tokens.slice();
    last.tokens[last.tokens.length - 1] = appendToList(block, chunk);
  } else {
    last.tokens = [
      {
        type: 'text',
        raw: text,
        text,
        tokens: [{ type: 'text', raw: text, text, escaped: false }],
      },
    ];
  }
  items[items.length - 1] = last;
  return { ...list, raw: list.raw + chunk, items };
}

export function classifyList(token: Tokens.List): OpenList | undefined {
  if (token.raw.endsWith('\n') || token.raw.includes('<') || !endsInProse(token)) return;
  return { kind: 'list', token, last: token.raw.slice(-3), spaces: '' };
}

export function extendList(state: OpenList, chunk: string, links: Links) {
  const last = literalTail(state.last, chunk);
  if (last === undefined) return;
  const delta = state.spaces + chunk;
  const body = delta.trimEnd();
  const spaces = delta.slice(body.length);
  const token = body ? appendToList(state.token, body) : state.token;
  const next: OpenList = { kind: 'list', token, last, spaces };
  // The tokenizer trims the final item. Lexer.blockTokens then turns
  // one trailing space into a newline or emits a separate space token.
  // Preserve the real spaces for the next write, even across snapshots.
  const block = spaces.length === 1 ? { ...token, raw: `${token.raw}\n` } : token;
  const tokens = withLinks([block], links);
  if (spaces.length > 1) tokens.push({ type: 'space', raw: spaces });
  return { tokens, next };
}

const sibling = /^ {0,3}(?:[-*+]|\d{1,9}[.)]) +(?:\p{L}|\[|\x60|\*\*[\p{L}\x60])/u;

// A confirmed sibling with a non-rule body cannot turn into a
// thematic break or be absorbed into the preceding item. Start Marked
// there, including any trailing whitespace from the original source.
// Keep tasks and possible HTML anchors together because they can depend
// on the queue or inline state from earlier items.
export function resumeList(
  list: Tokens.List,
  src: string,
  lex: (text: string) => TokensList,
  recovering = false,
): TokensList | undefined {
  if (list.items.length < 2 || /\[[ xX]\]/.test(src) || /<a/i.test(src)) return;
  let offset = list.raw.trimEnd().length;
  for (let i = list.items.length - 1; i > 0; i--) {
    const item = list.items[i];
    if (!item) return;
    offset -= item.raw.length;
    if (!sibling.test(item.raw)) continue;
    if (offset <= 0 || src[offset - 1] !== '\n' || !src.startsWith(item.raw, offset)) return;
    if (recovering && (src.indexOf(']:') < offset || !localMarkers(src.slice(offset)))) return;
    const suffix = lex(detach(src.slice(offset)));
    if (recovering && Object.keys(suffix.links).length) return;
    const fresh = suffix[0];
    if (!isToken(fresh, 'list') || fresh.ordered !== list.ordered) return;
    const kept = list.items.slice(0, i);
    if (list.loose !== fresh.loose) {
      // A completed blank between siblings still makes the whole list
      // loose. Match Marked's final pass on the newly lexed items only.
      if (!list.loose || !kept.some((item) => item.raw.endsWith('\n\n'))) return;
      fresh.loose = true;
      for (const next of fresh.items) {
        next.loose = true;
        for (const child of next.tokens) {
          if (child.type === 'text') child.type = 'paragraph';
        }
      }
    }
    suffix[0] = {
      ...fresh,
      start: list.start,
      raw: src.slice(0, offset) + fresh.raw,
      items: kept.concat(fresh.items),
    };
    return suffix;
  }
  return;
}

// A run of literal GFM tasks. Keep the last line provisional.
// Mixed bullets, nested items and ambiguous whitespace need the list
// grammar. After a gap we only admit a new letter-led block or EOF.
const taskPrefix = /^[-*+] \[[xX ]\] /;

// Store the offset only on lists recognized here. The immutable snapshot
// is the key, so no stream can accidentally resume another stream's list.
const taskPrefixCache = new WeakMap<Tokens.List, { offset: number; count: number }>();

// A partial checkbox can still be a non-task item. Let Marked see the
// preceding complete task as well, so it decides how to split the lines
// and handles the synthetic LF for a trailing space.
const incomplete = /^[-*+](?: (?:\[(?:[xX ](?:\] ?)?)?)?)?$/;

type Cut = { count: number; offset: number };
const nestedCuts = new WeakMap<Tokens.List, Cut>();

// In Marked each task removes a checkbox from the last matching inline
// job. Only allow one such job per parent and none inside a child.
// In particular a partial indented '-' can form a Setext heading and
// change the FIRST task's inline text, even when its raw did not change.
const nestedParent = /^[-+*] \[[ xX]\] \p{L}[^\n<[]*(?:\n {2}[-+*] \p{L}[^\n<[]*)*\n?$/u;

function nestedCut(list: Tokens.List): Cut | undefined {
  if (list.loose || list.ordered) return;
  let cursor = 0;
  let cut: Cut | undefined;
  for (let i = 0; i < list.items.length; i++) {
    const item = list.items[i];
    if (!item) return;
    if (!item.task) {
      if (i !== list.items.length - 1 || !incomplete.test(item.raw)) return;
      break;
    }
    if (!nestedParent.test(item.raw) || item.tokens[0]?.type !== 'checkbox') return;
    cut = { count: i, offset: cursor };
    cursor += item.raw.length;
  }
  return cut;
}

// Both the stored list and the newly parsed suffix must be tight.
// A single eligible replacement token suffices for the splice. Longer
// outputs or changes in checkbox ownership require a complete list pass.
export function resumeNestedTasks(
  list: Tokens.List,
  src: string,
  lex: (text: string) => TokensList,
): TokensList | undefined {
  if (list.items.length < 2 || !list.raw.includes('\n  ')) return;
  const cut = nestedCuts.get(list) ?? nestedCut(list);
  if (!cut?.count || src[cut.offset - 1] !== '\n') return;
  const prefix = list.raw.slice(0, cut.offset);
  if (!src.startsWith(prefix)) return;
  const tail = lex(detach(src.slice(cut.offset)));
  const next = tail[0];
  if (tail.length !== 1 || !isToken(next, 'list')) return;
  const fresh = nestedCut(next);
  if (!fresh) return;
  const merged = {
    ...next,
    raw: prefix + next.raw,
    items: list.items.slice(0, cut.count).concat(next.items),
  };
  nestedCuts.set(merged, { count: cut.count + fresh.count, offset: cut.offset + fresh.offset });
  tail[0] = merged;
  return tail;
}

function pendingTask(
  src: string,
  start: number,
  pos: number,
  items: Tokens.ListItem[],
  lex: (source: string) => TokensList,
): Tokens.List | undefined {
  const last = items.at(-1);
  if (!last || items.length < 2) return;
  const cursor = pos - last.raw.length;
  const tail = lex(detach(src.slice(cursor)));
  const block = tail[0];
  if (
    tail.length !== 1 ||
    !isToken(block, 'list') ||
    block.loose !== last.loose ||
    block.ordered ||
    block.items.length !== 2 ||
    block.raw.length !== src.length - cursor
  )
    return;
  items.pop();
  const saved = { count: items.length, offset: cursor - start };
  items.push(...block.items);
  const list = { ...block, raw: src.slice(start, cursor) + block.raw, items };
  taskPrefixCache.set(list, saved);
  return list;
}

// In a loose list the checkbox moves into a paragraph. The second
// separator LF is also part of the item's text and the paragraph raw.
function taskItem(line: string, separator: string, loose: boolean): Tokens.ListItem {
  const text = line.slice(6);
  const checked = line[3] !== ' ';
  const box: Tokens.Checkbox = { type: 'checkbox', raw: line.slice(2, 6), checked };
  const literal: Tokens.Text = { type: 'text', raw: text, text, escaped: false };
  const raw = line + separator;
  const body = separator.length === 2 ? `${text}\n` : text;
  return {
    type: 'list_item',
    raw,
    task: true,
    loose,
    text: body,
    tokens: loose
      ? [{ type: 'paragraph', raw: box.raw + body, text: box.raw + text, tokens: [box, literal] }]
      : [box, { type: 'text', raw: text, text, tokens: [literal] }],
    checked,
  };
}

export function simpleTasks(
  src: string,
  start: number,
  lex: (source: string) => TokensList,
  previous?: Tokens.List,
): Tokens.List | undefined {
  const bullet = src[start];
  const resume = previous && taskPrefixCache.get(previous);
  // The final item's raw gains a newline only when a sibling arrives.
  // Recheck it and any new rows before accepting the shared prefix.
  const reuse = previous && resume && src.startsWith(previous.raw.slice(0, resume.offset), start);
  const items: Tokens.ListItem[] = reuse ? previous.items.slice(0, resume.count) : [];
  let pos = reuse ? start + resume.offset : start;
  let loose = !!(reuse && previous.loose);
  while (pos < src.length) {
    if (src[pos] !== bullet) return;
    const lf = src.indexOf('\n', pos);
    const end = lf < 0 ? src.length : lf;
    const line = detach(src.slice(pos, end));
    const text = line.slice(6);
    if (!taskPrefix.test(line) || !literalLine(text)) {
      if (lf < 0 && incomplete.test(line)) return pendingTask(src, start, pos, items, lex);
      return;
    }
    if (line.endsWith(' ')) {
      if (lf < 0 && !line.endsWith('  ')) return pendingTask(src, start, pos, items, lex);
      return;
    }
    const terminal = lf === src.length - 1;
    const gap = lf >= 0 && src[lf + 1] === '\n';
    const siblingGap = gap && src[lf + 2] === bullet;
    if (siblingGap && !loose) {
      // Reclassify once. An invalid or changing sibling must still pass
      // the remaining scan, otherwise the entire list goes back to Marked.
      loose = true;
      for (let i = 0; i < items.length; i++) {
        const old = items[i];
        if (!old) return;
        items[i] = taskItem(old.raw.slice(0, -1), '\n', true);
      }
    }
    const last = lf < 0 || terminal || (gap && !siblingGap);
    items.push(taskItem(line, last ? '' : siblingGap ? '\n\n' : '\n', loose));
    if (last) {
      if (gap && lf + 2 < src.length && !/^\p{L}/u.test(src.slice(lf + 2))) return;
      const raw = src.slice(start, terminal ? src.length : end);
      const list: Tokens.List = {
        type: 'list',
        raw,
        ordered: false,
        start: '',
        loose,
        items,
      };
      if (items.length > 1)
        taskPrefixCache.set(list, { offset: pos - start, count: items.length - 1 });
      return list;
    }
    pos = lf + (siblingGap ? 2 : 1);
  }
  return;
}
