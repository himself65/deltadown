// biome-ignore-all lint/suspicious/noArrayIndexKey: A stream replaces and adds tokens in place.
import { decodeNamedCharacterReference } from 'decode-named-character-reference';
import { createIncrementalLexer, isPendingTag, isTag, type MarkdownOptions } from 'deltadown';
import type { MarkedToken, Token, Tokens } from 'marked';
import {
  type ComponentProps,
  type ComponentType,
  createContext,
  createElement,
  Fragment,
  type JSX,
  memo,
  type ReactNode,
  useContext,
  useMemo,
  useRef,
} from 'react';
import { closeOpen, ready } from './close.js';

type ElementName =
  | 'a'
  | 'blockquote'
  | 'br'
  | 'code'
  | 'del'
  | 'em'
  | 'h1'
  | 'h2'
  | 'h3'
  | 'h4'
  | 'h5'
  | 'h6'
  | 'hr'
  | 'img'
  | 'input'
  | 'li'
  | 'ol'
  | 'p'
  | 'pre'
  | 'strong'
  | 'table'
  | 'tbody'
  | 'td'
  | 'th'
  | 'thead'
  | 'tr'
  | 'ul';

/** Your components, or other elements, in place of the plain ones. They get the same props. */
export type Components = {
  [Name in ElementName]?: ComponentType<ComponentProps<Name>> | keyof JSX.IntrinsicElements;
};

/** What a component for one of your tags gets. */
export interface TagProps {
  /** The name of the tag, as you wrote it in `tags`. */
  name: string;
  /** The text between the tags. While the tag is open, the part that has arrived. */
  text: string;
  /** The attributes that `options.tags` lists for this tag. */
  attributes: Record<string, string>;
  /** False until the closing tag has arrived. */
  done: boolean;
}

interface Looks {
  components?: Components | undefined;
  /** Components for your own tags, by name. */
  tags?: Record<string, ComponentType<TagProps>> | undefined;
}

export interface MarkdownProps extends Looks {
  /** The complete text so far. */
  children: string;
  /** The grammar, as for `createIncrementalLexer`. A name in `tags` needs no rule of its own. */
  options?: MarkdownOptions | undefined;
  /** Shows `**bold` as bold before the closing marks arrive. True by default. */
  parseIncompleteMarkdown?: boolean | undefined;
}

export interface TokensProps extends Looks {
  /** The tokens of a stream that you keep yourself. */
  tokens: Token[];
}

const LooksContext = createContext<Looks>({});

/** Draws Markdown that is still arriving. What did not change is not drawn again. */
export function Markdown(props: MarkdownProps | TokensProps): ReactNode {
  const components = useSame(props.components);
  const tags = useSame(props.tags);
  const looks = useMemo(() => ({ components, tags }), [components, tags]);
  return (
    <LooksContext.Provider value={looks}>
      {'tokens' in props ? draw(props.tokens) : <Stream {...props} />}
    </LooksContext.Provider>
  );
}

function Stream({ children, options, tags, parseIncompleteMarkdown = true }: MarkdownProps) {
  // Options are small and often written in place, so they are compared by value.
  const key = JSON.stringify([options ?? {}, Object.keys(tags ?? {})]);
  const [stream, cjk] = useMemo(() => {
    const [options, names]: [MarkdownOptions, string[]] = JSON.parse(key);
    const rules = Object.fromEntries(names.map((name) => [name, {}]));
    const stream = createIncrementalLexer({ ...options, tags: { ...rules, ...options.tags } });
    return [stream, options.cjkEmphasis];
  }, [key]);
  return useMemo(() => {
    if (!parseIncompleteMarkdown) return draw(stream.update(children));
    return draw(closeOpen(stream.update(children.slice(0, ready(children))), cjk));
  }, [stream, cjk, children, parseIncompleteMarkdown]);
}

/** Keeps the previous object while its entries are the same. */
function useSame<T extends object | undefined>(next: T): T {
  const last = useRef(next);
  const [before, now] = [last.current, next].map((object) => new Map(Object.entries(object ?? {})));
  const same =
    before?.size === now?.size && [...(now ?? [])].every(([k, v]) => before?.get(k) === v);
  if (!same) last.current = next;
  return last.current;
}

// Tokens are only replaced or added in order, so the position is the key. The lexer returns the
// same object for a part that did not change, and `memo` stops there.
function draw(tokens: Token[]): ReactNode {
  return tokens.map((token, i) => {
    if (token.type === 'text' && !token.tokens)
      return isPendingTag(token) ? '' : decode(token.text);
    return <Part key={i} token={token} />;
  });
}

const Part = memo(function Part({ token }: { token: Token }): ReactNode {
  const { components, tags } = useContext(LooksContext);
  const element = (name: ElementName, props: object | null, ...children: ReactNode[]) =>
    createElement((components?.[name] ?? name) as 'p', props, ...children);

  if (isTag(token)) {
    const { name, attributes, done } = token;
    const Tag = tags?.[name];
    const text = decode(token.text);
    if (!Tag) return text;
    const values = Object.entries(attributes).map(([key, value]) => [key, decode(value)]);
    return <Tag name={name} text={text} attributes={Object.fromEntries(values)} done={done} />;
  }

  const t = token as MarkedToken;
  switch (t.type) {
    case 'text':
      return draw(t.tokens ?? []);
    case 'escape':
      return t.text;
    case 'paragraph':
      return element('p', null, draw(t.tokens));
    case 'heading':
      return element(`h${t.depth}` as 'h1', null, draw(t.tokens));
    case 'strong':
    case 'em':
    case 'del':
    case 'blockquote':
      return element(t.type, null, draw(t.tokens));
    case 'codespan':
      return element('code', null, t.text);
    case 'br':
    case 'hr':
      return element(t.type, null);
    case 'code': {
      const language = /^\S+/.exec(decode(t.lang ?? ''))?.[0];
      const props = language ? { className: `language-${language}` } : null;
      return element('pre', null, element('code', props, `${t.text.replace(/\n$/, '')}\n`));
    }
    case 'link': {
      const href = decode(t.href);
      if (!safe.test(href)) return draw(t.tokens);
      return element('a', { href, title: t.title ? decode(t.title) : undefined }, draw(t.tokens));
    }
    case 'image': {
      // The address of a picture can carry what the model knows to any server. Without an `img`
      // component there is only the text.
      const src = decode(t.href);
      const alt = plain(t.tokens);
      if (!components?.img || !src || !safe.test(src)) return alt;
      return element('img', { src, alt, title: t.title ? decode(t.title) : undefined });
    }
    case 'html':
      // Models write <br> in the cells of a table. All other HTML is text.
      if (/^<br\s*\/?>\s*$/i.test(t.raw)) return element('br', null);
      return t.block ? element('p', null, t.raw.trimEnd()) : t.raw;
    case 'list': {
      const start = t.ordered && t.start !== 1 ? Number(t.start) : undefined;
      const className = t.items.some((item) => item.task) ? 'contains-task-list' : undefined;
      const items = t.items.map((item, i) => <Item key={i} item={item} />);
      return element(t.ordered ? 'ol' : 'ul', { className, start }, items);
    }
    case 'checkbox': {
      const props = { type: 'checkbox', disabled: true, checked: t.checked };
      return <Fragment>{element('input', props)} </Fragment>;
    }
    case 'table': {
      const rows = t.rows.map((cells, i) => <Row key={i} cells={cells} />);
      const head = element('thead', null, <Row cells={t.header} />);
      return element('table', null, head, rows.length ? element('tbody', null, rows) : null);
    }
    default:
      return null; // blank lines and link definitions
  }
});

const Item = memo(function Item({ item }: { item: Tokens.ListItem }) {
  const Li = useContext(LooksContext).components?.li ?? 'li';
  return <Li className={item.task ? 'task-list-item' : undefined}>{draw(item.tokens)}</Li>;
});

const Row = memo(function Row({ cells }: { cells: Tokens.TableCell[] }) {
  const Tr = useContext(LooksContext).components?.tr ?? 'tr';
  return (
    <Tr>
      {cells.map((cell, i) => (
        <Cell key={i} cell={cell} />
      ))}
    </Tr>
  );
});

const Cell = memo(function Cell({ cell }: { cell: Tokens.TableCell }) {
  const { components } = useContext(LooksContext);
  const Td = cell.header ? (components?.th ?? 'th') : (components?.td ?? 'td');
  return <Td style={cell.align ? { textAlign: cell.align } : undefined}>{draw(cell.tokens)}</Td>;
});

const plain = (tokens: Token[]): string =>
  tokens
    .map((t) => ('tokens' in t && t.tokens ? plain(t.tokens) : 'text' in t ? decode(t.text) : ''))
    .join('');

/** http, https, mailto, tel, and addresses without a protocol. */
const safe = /^(?:(?:https?|mailto|tel):|[^:/?#]*(?:[/?#]|$))/i;

// Marked leaves entities to the browser. React shows text as it is.
function decode(text: string): string {
  if (!text.includes('&')) return text;
  return text.replace(
    /&(?:#(\d{1,7})|#x([\da-f]{1,6})|([a-z][a-z\d]*));/gi,
    (all, dec, hex, name) => {
      if (name) return decodeNamedCharacterReference(name) || all;
      const code = dec ? Number(dec) : Number.parseInt(hex, 16);
      const valid = code > 0 && code <= 0x10ffff && (code < 0xd800 || code > 0xdfff);
      return valid ? String.fromCodePoint(code) : '\ufffd';
    },
  );
}
