/* eslint-disable @eslint-react/no-array-index-key -- A stream replaces and adds tokens in place. */
import { decodeNamedCharacterReference } from 'decode-named-character-reference';
import {
  createIncrementalLexer,
  type FootnoteToken,
  isFootnote,
  isFootnoteReference,
  isMath,
  isPendingTag,
  isTag,
  type MarkdownOptions,
} from 'deltadown';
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
  useId,
  useMemo,
  useRef,
} from 'react';
import { closeOpen, ends, ready } from './close.js';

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
} & {
  /** A formula. Needs `options.math`. */
  math?: ComponentType<MathProps>;
  /** A whole block of code, in place of `pre` and `code`. */
  codeBlock?: ComponentType<CodeBlockProps>;
  /** Plain text. */
  text?: ComponentType<{ children: string }>;
};

/** What a component for formulas gets. */
export interface MathProps {
  /** The formula without `$$` or `\\(`. */
  text: string;
  /** True for a formula on lines of its own. */
  display: boolean;
  /** False until the formula is complete. */
  done: boolean;
}

/** What a component for a block of code gets. */
export interface CodeBlockProps {
  code: string;
  /** The first word after the fence, or an empty string. */
  language: string;
  /** What follows the language. */
  meta: string;
  /** False until the closing fence has arrived. */
  done: boolean;
}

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

/** An element that a reader such as `@deltadown/react/html` found in HTML. */
export interface ElementToken extends Tokens.Generic {
  type: 'element';
  name: string;
  props: Record<string, unknown>;
  tokens: Token[];
}

export interface Looks {
  components?: Components | undefined;
  /** Components for your own tags, by name. */
  tags?: Record<string, ComponentType<TagProps>> | undefined;
  /** Components for blocks of code in these languages, such as `mermaid`. */
  languages?: Record<string, ComponentType<CodeBlockProps>> | undefined;
  /** Draws the text of a block of code in color. */
  highlight?: ComponentType<CodeBlockProps> | undefined;
  /** Draws HTML. Without it, HTML is text. */
  html?: ((tokens: Token[]) => Token[]) | undefined;
  /** Draws a whole block of the document. What it returns `undefined` for is drawn as usual. */
  block?: ((token: Token) => ReactNode | undefined) | undefined;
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

interface Notes {
  /** The start of the ids of this text on the page. */
  id: string;
  /** The labels that have a note. */
  labels: ReadonlySet<string>;
  /** More text can arrive, and notes with it. */
  open: boolean;
}

const NotesContext = createContext<Notes>({ id: '', labels: new Set(), open: false });

/** Draws Markdown that is still arriving. What did not change is not drawn again. */
export function Markdown(props: MarkdownProps | TokensProps): ReactNode {
  const components = useSame(props.components);
  const tags = useSame(props.tags);
  const languages = useSame(props.languages);
  const { highlight, html, block } = props;
  const looks = useMemo(
    () => ({ components, tags, languages, highlight, html, block }),
    [components, tags, languages, highlight, html, block],
  );
  return (
    <LooksContext.Provider value={looks}>
      {'tokens' in props ? <Blocks tokens={props.tokens} /> : <Stream {...props} />}
    </LooksContext.Provider>
  );
}

function Stream({ children, options, tags, parseIncompleteMarkdown = true }: MarkdownProps) {
  // Options are small and often written in place, so they are compared by value.
  const key = JSON.stringify([options ?? {}, Object.keys(tags ?? {})]);
  const [stream, settings] = useMemo(() => {
    const [options, names] = JSON.parse(key) as [MarkdownOptions, string[]];
    const rules = Object.fromEntries(names.map((name) => [name, {}]));
    const stream = createIncrementalLexer({ ...options, tags: { ...rules, ...options.tags } });
    return [stream, options];
  }, [key]);
  const tokens = useMemo(() => {
    if (!parseIncompleteMarkdown) return stream.update(children);
    const end = ready(children, settings);
    const tokens = stream.update(children.slice(0, end));
    // The end of a block of code is shown at once: its diagram should not wait for the next word.
    if (end < children.length && ends(tokens, children.slice(end))) return stream.update(children);
    return closeOpen(tokens, settings.cjkEmphasis);
  }, [stream, settings, children, parseIncompleteMarkdown]);
  return <Blocks tokens={tokens} open={parseIncompleteMarkdown} />;
}

const Blocks = memo(function Blocks({ tokens, open = false }: { tokens: Token[]; open?: boolean }) {
  const looks = useContext(LooksContext);
  const notes = tokens.filter(isFootnote);
  const id = useId();
  const key = JSON.stringify(notes.map((note) => note.label));
  const context = useMemo<Notes>(
    () => ({ id, labels: new Set(JSON.parse(key) as string[]), open }),
    [id, key, open],
  );
  const { block } = looks;
  const text = notes.length ? tokens.filter((token) => !isFootnote(token)) : tokens;
  return (
    <NotesContext.Provider value={context}>
      {draw(text, looks, block && ((token) => block(token)))}
      {notes.length > 0 && <NoteList notes={notes} />}
    </NotesContext.Provider>
  );
});

function NoteList({ notes }: { notes: FootnoteToken[] }) {
  const looks = useContext(LooksContext);
  const { id } = useContext(NotesContext);
  const Li = looks.components?.li ?? 'li';
  const Ol = looks.components?.ol ?? 'ol';
  const sorted = [...notes].sort((a, b) => a.number - b.number);
  return (
    <section data-footnotes="">
      <Ol>
        {sorted.map((note) => (
          <Li key={note.number} id={`${id}note-${String(note.number)}`} value={note.number}>
            <Note tokens={note.tokens} />
          </Li>
        ))}
      </Ol>
    </section>
  );
}

const Note = memo(function Note({ tokens }: { tokens: Token[] }) {
  return draw(tokens, useContext(LooksContext));
});

function NoteLink({ label, number, raw }: { label: string; number: number; raw: string }) {
  const { id, labels, open } = useContext(NotesContext);
  const A = useContext(LooksContext).components?.a ?? 'a';
  if (labels.has(label))
    return (
      <sup>
        <A href={`#${id}note-${String(number)}`}>{number}</A>
      </sup>
    );
  // The note of a number is still to come. Other brackets may be no note at all.
  return open && /^\d+$/.test(label) ? <sup>{number}</sup> : raw;
}

/* eslint-disable react-hooks/refs -- The result depends only on the values so far, so a render that React throws away does no harm. */
/** Keeps the previous object while its entries are the same. */
function useSame<T extends object | undefined>(next: T): T {
  const lastRef = useRef(next);
  const [before, now] = [lastRef.current, next].map(
    (object) => new Map(Object.entries(object ?? {})),
  );
  const same =
    before?.size === now?.size && [...(now ?? [])].every(([k, v]) => before?.get(k) === v);
  if (!same) lastRef.current = next;
  return lastRef.current;
}
/* eslint-enable react-hooks/refs */

// Tokens are only replaced or added in order, so the position is the key. The lexer returns the
// same object for a part that did not change, and `memo` stops there.
function draw(
  tokens: Token[],
  { html, components }: Looks,
  block?: (token: Token) => ReactNode | undefined,
): ReactNode {
  const Text = components?.text;
  return (html?.(tokens) ?? tokens).map((token, i) => {
    if (token.type === 'text' && !token.tokens) {
      const text = isPendingTag(token) ? '' : decode((token as Tokens.Text).text);
      return Text ? <Text key={i}>{text}</Text> : text;
    }
    const own = block?.(token);
    return own === undefined ? <Part key={i} token={token} /> : <Fragment key={i}>{own}</Fragment>;
  });
}

const Part = memo(function Part({ token }: { token: Token }): ReactNode {
  const looks = useContext(LooksContext);
  const { components, tags, languages, highlight } = looks;
  const element = (name: ElementName, props: object | null, ...children: ReactNode[]) =>
    createElement((components?.[name] ?? name) as 'p', props, ...children);

  if (isTag(token)) {
    const { name, attributes, done } = token;
    const Tag = tags?.[name];
    const text = decode(token.text);
    if (!Tag) return text;
    const values = Object.entries(attributes).map(([key, value]) => [key, decode(value)] as const);
    return <Tag name={name} text={text} attributes={Object.fromEntries(values)} done={done} />;
  }

  if (isMath(token)) {
    const { text, display, done, raw } = token;
    const Formula = components?.math;
    if (Formula) return <Formula text={text} display={display} done={done} />;
    return display ? element('pre', null, element('code', null, raw)) : element('code', null, raw);
  }
  if (isFootnoteReference(token)) return <NoteLink {...token} />;
  if (token.type === 'element') {
    const { name, props, tokens }: ElementToken = token as ElementToken;
    if (name === 'img' && !components?.img) return props.alt as string;
    const children = tokens.length ? draw(tokens, looks) : undefined;
    return createElement((components?.[name as ElementName] ?? name) as 'p', props, children);
  }

  const t = token as MarkedToken;
  switch (t.type) {
    case 'text':
      return draw(t.tokens ?? [], looks);
    case 'escape':
      return t.text;
    case 'paragraph':
      return element('p', null, draw(t.tokens, looks));
    case 'heading':
      return element(`h${String(t.depth)}` as 'h1', null, draw(t.tokens, looks));
    case 'strong':
    case 'em':
    case 'del':
    case 'blockquote':
      return element(t.type, null, draw(t.tokens, looks));
    case 'codespan':
      return element('code', null, t.text);
    case 'br':
    case 'hr':
      return element(t.type, null);
    case 'code': {
      const [, language = '', meta = ''] = /^(\S*)\s*(.*)/.exec(decode(t.lang ?? '')) ?? [];
      const code = t.text.replace(/\n$/, '');
      const Block =
        (Object.hasOwn(languages ?? {}, language) ? languages?.[language] : undefined) ??
        components?.codeBlock;
      const props = { code, language, meta };
      if (Block) return <Block {...props} done={isClosed(t)} />;
      const Colored = highlight;
      const inside = Colored ? <Colored {...props} done={isClosed(t)} /> : `${code}\n`;
      const name = language ? { className: `language-${language}` } : null;
      return element('pre', null, element('code', name, inside));
    }
    case 'link': {
      const href = decode(t.href);
      if (!safe.test(href)) return draw(t.tokens, looks);
      return element(
        'a',
        { href, title: t.title ? decode(t.title) : undefined },
        draw(t.tokens, looks),
      );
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
  const looks = useContext(LooksContext);
  const Li = looks.components?.li ?? 'li';
  return <Li className={item.task ? 'task-list-item' : undefined}>{draw(item.tokens, looks)}</Li>;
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
  const looks = useContext(LooksContext);
  const { components } = looks;
  const Td = cell.header ? (components?.th ?? 'th') : (components?.td ?? 'td');
  return (
    <Td style={cell.align ? { textAlign: cell.align } : undefined}>{draw(cell.tokens, looks)}</Td>
  );
});

const plain = (tokens: Token[]): string =>
  tokens
    .map((t) =>
      'tokens' in t && t.tokens
        ? plain(t.tokens)
        : 'text' in t
          ? decode((t as Tokens.Text).text)
          : '',
    )
    .join('');

/** Indented code ends with the text after it, and a fence with another fence. */
function isClosed({ raw }: Tokens.Code): boolean {
  const fence = /^ {0,3}(`{3,}|~{3,})/.exec(raw)?.[1];
  if (!fence) return true;
  let end = raw.length;
  while (raw.charAt(end - 1) === '\n') end--;
  const start = raw.lastIndexOf('\n', end - 1) + 1;
  const last = start ? raw.slice(start, end).trim() : '';
  return last.length >= fence.length && !last.replaceAll(fence.charAt(0), '');
}

/** http, https, mailto, tel, and addresses without a protocol. */
export const safe = /^(?:(?:https?|mailto|tel):|[^:/?#]*(?:[/?#]|$))/i;

// Marked leaves entities to the browser. React shows text as it is.
export function decode(text: string): string {
  if (!text.includes('&')) return text;
  return text.replace(
    /&(?:#(\d{1,7})|#x([\da-f]{1,6})|([a-z][a-z\d]*));/gi,
    (all, dec?: string, hex?: string, name?: string) => {
      if (name) return decodeNamedCharacterReference(name) || all;
      const code = dec ? Number(dec) : Number.parseInt(hex ?? '', 16);
      const valid = code > 0 && code <= 0x10ffff && (code < 0xd800 || code > 0xdfff);
      return valid ? String.fromCodePoint(code) : '\ufffd';
    },
  );
}
