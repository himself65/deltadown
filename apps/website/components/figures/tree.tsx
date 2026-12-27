import type { MarkedToken, Token, Tokens } from 'marked';
import { isPendingTag, isTag } from 'deltadown';
import { cn } from '@/lib/cn';

interface Row {
  token: object;
  depth: number;
  name: string;
  text: string;
}

const short = (text: string) => text.replace(/\n/g, '↵');

/** Every object of a snapshot that a renderer would draw, in order. */
export function rows(tokens: Token[]): Row[] {
  const list: Row[] = [];
  const visit = (token: Token, depth: number) => {
    const name = isPendingTag(token) ? 'text, pending' : isTag(token) && !token.done ? 'tag, open' : token.type;
    const add = (object: object, name: string, text: string, depth: number) =>
      list.push({ token: object, depth, name, text: short(text) });
    if (token.type === 'space') return;
    const t = token as MarkedToken;
    if (t.type === 'table') {
      add(t, name, `${String(t.header.length)} columns, ${String(t.rows.length)} rows`, depth);
      for (const cells of [t.header, ...t.rows]) {
        add(cells, 'row', cells.map((cell: Tokens.TableCell) => cell.text).join(' | '), depth + 1);
      }
      return;
    }
    if (t.type === 'list') {
      add(t, name, `${String(t.items.length)} items`, depth);
      for (const item of t.items) {
        add(item, 'item', item.raw, depth + 1);
        for (const child of item.tokens) visit(child, depth + 2);
      }
      return;
    }
    add(token, name, token.raw, depth);
    if ('tokens' in token && token.tokens && !isTag(token)) for (const child of token.tokens) visit(child, depth + 1);
  };
  for (const token of tokens) visit(token, 0);
  return list;
}

/** The tokens of one snapshot. The mark shows objects the last write made, the others are the same as before. */
export function Tree({ list, before }: { list: Row[]; before: Set<object> }) {
  return (
    <ol className="font-mono text-xs leading-6">
      {list.map(({ token, depth, name, text }, i) => {
        const fresh = !before.has(token);
        return (
          // oxlint-disable-next-line @eslint-react/no-array-index-key -- A write adds and replaces rows in place.
          <li key={i} className={cn('flex items-baseline gap-2 whitespace-pre', !fresh && 'text-fd-muted-foreground')}>
            <i aria-hidden className={cn('h-2.5 w-1 shrink-0 self-center', fresh && 'bg-pen')} />
            <span style={{ paddingInlineStart: `${String(depth)}rem` }} className={cn('shrink-0', fresh && 'font-medium')}>
              {name}
            </span>
            <span className="truncate opacity-75">{text}</span>
          </li>
        );
      })}
    </ol>
  );
}
