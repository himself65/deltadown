import type { MarkedToken, Token, Tokens } from 'marked';
import {
  createIncrementalLexer,
  type FootnoteToken,
  isFootnote,
  isFootnoteReference,
  isMath,
  isPendingTag,
  isTag,
  type MarkdownOptions,
} from '../index.js';
import { closeOpen, ends, ready } from './close.js';
import { createPendingReader } from './pending.js';
import { decode, type ElementToken, isClosed, type Props, plain, readCode, safe } from './text.js';

export { closeOpen, ends, ready } from './close.js';
export { html } from './html.js';
export { type ArrivingTag, createPendingReader, type ReadPending } from './pending.js';
export {
  decode,
  type ElementToken,
  isClosed,
  type Props,
  plain,
  readCode,
  safe,
} from './text.js';

/** What to draw. A part that did not change is the same object as before. */
export type View = TextView | ElementView | PartView;

export interface TextView {
  kind: 'text';
  text: string;
}

export interface ElementView {
  kind: 'element';
  /** The name of an HTML element from a fixed list. It never comes from the text as it is. */
  name: string;
  /** Attributes by their names in HTML. Addresses are checked. */
  props: Props;
  children: readonly View[];
}

/** A part that a component of the application can draw. Without one, draw `children`. */
export type PartView = { children: readonly View[] } & (
  | { kind: 'tag'; props: TagProps }
  | { kind: 'math'; props: MathProps }
  | { kind: 'code'; props: CodeBlockProps }
);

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
  /** True while the opening tag is still arriving, only with `pendingTags`. */
  pending?: true;
}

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

export interface ViewSettings {
  /** The grammar, as for `createIncrementalLexer`. A name in `tags` needs no rule of its own. */
  options?: MarkdownOptions | undefined;
  /** The names of your tags. */
  tags?: readonly string[] | undefined;
  /**
   * Draws the component of a tag from the end of its name on, with `pending` and the attributes
   * that are complete. Without it, nothing is drawn until the opening tag is complete.
   */
  pendingTags?: boolean | undefined;
  /**
   * Shows pictures. The address of a picture can carry what the model knows to any server, so
   * without this there is only the text.
   */
  images?: boolean | undefined;
  /** Draws HTML: pass `html`. Without it, HTML is text. */
  html?: ((tokens: Token[]) => Token[]) | undefined;
  /** The start of the ids of footnotes. Set it if one page has more than one text with footnotes. */
  id?: string | undefined;
}

export interface MarkdownView {
  /**
   * Takes the complete text so far. While `streaming`, marks at the end that can still become
   * something else wait, and what is open is closed. Pass `false` with the last text.
   */
  update(text: string, streaming?: boolean): readonly View[];
}

/** Turns text that is still arriving into something that any framework can draw. */
export function createView(settings: ViewSettings = {}): MarkdownView {
  const { options = {}, tags = [], pendingTags = false, images = false, html, id = '' } = settings;
  const rules = Object.fromEntries(tags.map((name) => [name, {}]));
  const grammar = { ...options, tags: { ...rules, ...options.tags } };
  const stream = createIncrementalLexer(grammar);
  const pending = pendingTags ? createPendingReader(grammar) : undefined;

  // The lexer returns the same object for a part that did not change, so its views are kept with it.
  let known = new WeakMap<object, readonly View[]>();
  let context = '';
  let labels = new Set<string>();
  let open = true;

  const all = (tokens: Token[]): View[] => {
    const views: View[] = [];
    for (const token of html?.(tokens) ?? tokens) {
      let parts = known.get(token);
      if (!parts) {
        parts = draw(token);
        known.set(token, parts);
      }
      for (const view of parts) add(views, view);
    }
    return views;
  };

  // Unlike a token, each item, row or cell always produces one view.
  // Pass the renderer itself so a cache hit needs no per-item closure.
  const one = <T extends object>(key: T, make: (input: T) => ElementView): View => {
    const cached = known.get(key)?.[0];
    if (cached) return cached;
    const view = make(key);
    known.set(key, [view]);
    return view;
  };

  const draw = (token: Token): View[] => {
    if (isTag(token)) {
      const { name, attributes, done } = token;
      const text = decode(token.text);
      const values = Object.entries(attributes).map(([key, value]) => [key, decode(value)]);
      const props: TagProps = {
        name,
        text,
        attributes: Object.fromEntries(values) as TagProps['attributes'],
        done,
      };
      if ('pending' in token) props.pending = true;
      return [{ kind: 'tag', props, children: string(text) }];
    }
    if (isMath(token)) {
      const { text, display, done, raw } = token;
      const code = element('code', {}, string(raw));
      const children = [display ? element('pre', {}, [code]) : code];
      return [{ kind: 'math', props: { text, display, done }, children }];
    }
    if (isFootnoteReference(token)) {
      const { label, number, raw } = token;
      const text = string(String(number));
      if (labels.has(label))
        return [element('sup', {}, [element('a', { href: `#${noteId(number)}` }, text)])];
      // The note of a number is still to come. Other brackets may be no note at all.
      return open && /^\d+$/.test(label) ? [element('sup', {}, text)] : string(raw);
    }
    if (token.type === 'element') {
      const { name, props, tokens }: ElementToken = token as ElementToken;
      if (name === 'img' && !images) return string(String(props.alt ?? ''));
      return [element(name, props, all(tokens))];
    }

    const t = token as MarkedToken;
    switch (t.type) {
      case 'text':
        if (t.tokens) return all(t.tokens);
        return isPendingTag(t) ? [] : string(decode(t.text));
      case 'escape':
        return string(t.text);
      case 'paragraph':
        return [element('p', {}, all(t.tokens))];
      case 'heading':
        return [element(`h${String(t.depth)}`, {}, all(t.tokens))];
      case 'strong':
      case 'em':
      case 'del':
      case 'blockquote':
        return [element(t.type, {}, all(t.tokens))];
      case 'codespan':
        return [element('code', {}, string(t.text))];
      case 'br':
      case 'hr':
        return [element(t.type)];
      case 'code': {
        const props = readCode(t);
        const { language } = props;
        const name: Props = language ? { class: `language-${language}` } : {};
        const code = element('code', name, string(`${props.code}\n`));
        const children = [element('pre', {}, [code])];
        return [{ kind: 'code', props: { ...props, done: isClosed(t) }, children }];
      }
      case 'link': {
        const href = decode(t.href);
        if (!safe.test(href)) return all(t.tokens);
        return [element('a', { href, ...title(t.title) }, all(t.tokens))];
      }
      case 'image': {
        const src = decode(t.href);
        const alt = plain(t.tokens);
        if (!images || !src || !safe.test(src)) return string(alt);
        return [element('img', { src, alt, ...title(t.title) })];
      }
      case 'html':
        // Models write <br> in the cells of a table. All other HTML is text.
        if (/^<br\s*\/?>\s*$/i.test(t.raw)) return [element('br')];
        return t.block ? [element('p', {}, string(t.raw.trimEnd()))] : string(t.raw);
      case 'list': {
        const props: Props = t.items.some((item) => item.task)
          ? { class: 'contains-task-list' }
          : {};
        if (t.ordered && t.start !== 1) props.start = Number(t.start);
        const items = t.items.map((item) => one(item, drawItem));
        return [element(t.ordered ? 'ol' : 'ul', props, items)];
      }
      case 'checkbox': {
        const props: Props = { type: 'checkbox', disabled: true };
        if (t.checked) props.checked = true;
        return [element('input', props), { kind: 'text', text: ' ' }];
      }
      case 'table': {
        const head = one(t.header, drawHead);
        const rows = t.rows.map((cells) => one(cells, row));
        const children = rows.length ? [head, element('tbody', {}, rows)] : [head];
        return [element('table', {}, children)];
      }
      default:
        return []; // blank lines and link definitions
    }
  };

  const drawItem = (item: Tokens.ListItem) =>
    element('li', item.task ? { class: 'task-list-item' } : {}, all(item.tokens));

  const drawCell = (cell: Tokens.TableCell) => {
    const props: Props = cell.align ? { style: `text-align:${cell.align}` } : {};
    return element(cell.header ? 'th' : 'td', props, all(cell.tokens));
  };
  const row = (cells: Tokens.TableCell[]) =>
    element(
      'tr',
      {},
      cells.map((cell) => one(cell, drawCell)),
    );
  const drawHead = (cells: Tokens.TableCell[]) => element('thead', {}, [row(cells)]);

  const noteId = (number: number) => `${id}note-${String(number)}`;
  const drawNote = (note: FootnoteToken) => {
    const props = { id: noteId(note.number), value: note.number };
    return element('li', props, all(note.tokens));
  };
  const list = (notes: FootnoteToken[]) => {
    const items = [...notes].sort((a, b) => a.number - b.number).map((note) => one(note, drawNote));
    return element('section', { 'data-footnotes': '' }, [element('ol', {}, items)]);
  };

  const read = (text: string, streaming: boolean): Token[] => {
    if (!streaming) return stream.update(text);
    const end = ready(text, options);
    const tokens = stream.update(text.slice(0, end));
    // The end of a block of code is shown at once: its diagram should not wait for the next word.
    if (end < text.length && ends(tokens, text.slice(end))) return stream.update(text);
    return closeOpen(tokens, options.cjkEmphasis, pending);
  };

  return {
    update(text, streaming = true) {
      const tokens = read(text, streaming);
      if (!options.footnotes) return all(tokens);
      const notes = tokens.filter(isFootnote);
      const names = notes.map((note) => note.label);
      const now = JSON.stringify([streaming, names]);
      // A reference looks different once its note is there.
      if (now !== context) known = new WeakMap();
      context = now;
      labels = new Set(names);
      open = streaming;
      const views = all(tokens.filter((token) => !isFootnote(token)));
      return notes.length ? [...views, list(notes)] : views;
    },
  };
}

const element = (name: string, props: Props = {}, children: readonly View[] = []): ElementView => ({
  kind: 'element',
  name,
  props,
  children,
});

const string = (text: string): TextView[] => (text ? [{ kind: 'text', text }] : []);

const title = (title: string | null | undefined): Props => (title ? { title: decode(title) } : {});

/** Text next to text becomes one, as it is in HTML. */
function add(views: View[], view: View): void {
  const last = views[views.length - 1];
  if (view.kind === 'text' && last?.kind === 'text')
    views[views.length - 1] = { kind: 'text', text: last.text + view.text };
  else views.push(view);
}
