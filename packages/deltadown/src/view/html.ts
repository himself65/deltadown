import type { Token, Tokens } from 'marked';
import { decode, type ElementToken, type Props, safe } from './text.js';

// Turns HTML in the text into elements. Nothing is given to the browser as HTML: a tag becomes an
// element only if its name is in one of the lists below, with the attributes listed here.

const names = new Set(
  (
    'a abbr b bdi bdo blockquote br caption cite code col colgroup dd del details dfn div dl dt em ' +
    'figcaption figure h1 h2 h3 h4 h5 h6 hr i img ins kbd li mark ol p pre q rp rt ruby s samp ' +
    'small span strong sub summary sup table tbody td tfoot th thead time tr u ul var wbr'
  ).split(' '),
);
/** These disappear with everything in them. */
const dropped = new Set(
  (
    'applet audio canvas embed frame frameset head iframe math noembed noframes noscript object ' +
    'plaintext script select style svg template textarea title video xmp'
  ).split(' '),
);
const empty = new Set(['br', 'col', 'embed', 'frame', 'hr', 'img', 'wbr']);
/** Elements that end an open paragraph. */
const blocks =
  /^(?:blockquote|details|div|dl|figure|h[1-6]|hr|ol|p|pre|table|ul|paragraph|heading|list|code|space)$/;

// The end tag of these can be left out.
const ends: Record<string, string[]> = {
  li: ['li'],
  dt: ['dt', 'dd'],
  dd: ['dt', 'dd'],
  td: ['td', 'th'],
  th: ['td', 'th'],
  tr: ['td', 'th', 'tr'],
  thead: ['td', 'th', 'tr', 'thead', 'tbody', 'tfoot'],
  tbody: ['td', 'th', 'tr', 'thead', 'tbody', 'tfoot'],
  tfoot: ['td', 'th', 'tr', 'thead', 'tbody', 'tfoot'],
};
/** Where the parts of a table can stand. Anywhere else, only their content is shown. */
const parents: Record<string, string[]> = {
  caption: ['table'],
  colgroup: ['table'],
  col: ['colgroup'],
  thead: ['table'],
  tbody: ['table'],
  tfoot: ['table'],
  tr: ['thead', 'tbody', 'tfoot'],
  td: ['tr'],
  th: ['tr'],
};
const noText = new Set(['table', 'thead', 'tbody', 'tfoot', 'tr', 'colgroup']);

const pattern =
  /<!--[\s\S]*?(?:-->|$)|<[!?][^>]*(?:>|$)|<(\/?)([a-z][a-z0-9-]*)((?:[^>"']|"[^"]*"|'[^']*')*)>|<\/?[a-z][^<>]*$/gi;
const attribute = /([a-z][\w:-]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?/gi;

type Part =
  | { kind: 'text'; text: string }
  | { kind: 'open'; name: string; props: Props; closed: boolean }
  | { kind: 'close'; name: string };

const parsed = new WeakMap<Token, Part[]>();

function parse(token: Token): Part[] {
  const known = parsed.get(token);
  if (known) return known;
  const parts: Part[] = [];
  let at = 0;
  const text = (end: number) => {
    if (end > at) parts.push({ kind: 'text', text: token.raw.slice(at, end) });
  };
  for (const hit of token.raw.matchAll(pattern)) {
    if (hit.index < at) continue;
    text(hit.index);
    at = hit.index + hit[0].length;
    const [, slash, tag, attributes = ''] = hit;
    if (!tag) continue; // a comment, or a tag that has only half arrived
    const name = tag.toLowerCase();
    if (slash) parts.push({ kind: 'close', name });
    else {
      const closed = empty.has(name);
      parts.push({ kind: 'open', name, props: read(name, attributes), closed });
    }
  }
  text(token.raw.length);
  parsed.set(token, parts);
  return parts;
}

function read(name: string, source: string): Props {
  const props: Props = {};
  for (const [, key = '', double, single, bare] of source.matchAll(attribute)) {
    const value = decode(double ?? single ?? bare ?? '');
    const number = /^\d{1,5}$/.test(value) ? Number(value) : undefined;
    switch (key.toLowerCase()) {
      case 'title':
      case 'lang':
        props[key.toLowerCase()] = value;
        break;
      case 'dir':
        if (/^(?:ltr|rtl|auto)$/i.test(value)) props.dir = value.toLowerCase();
        break;
      case 'align':
        if (/^(?:left|right|center|justify)$/i.test(value) && name !== 'img')
          props.style = `text-align:${value.toLowerCase()}`;
        break;
      case 'href':
        if (name === 'a' && safe.test(value.trim())) props.href = value.trim();
        break;
      case 'src':
        if (name === 'img' && safe.test(value.trim())) props.src = value.trim();
        break;
      case 'alt':
        if (name === 'img') props.alt = value;
        break;
      case 'width':
      case 'height':
        if (name === 'img' && number) props[key.toLowerCase()] = number;
        break;
      case 'colspan':
      case 'rowspan':
        if ((name === 'td' || name === 'th') && number && number <= 100)
          props[key.toLowerCase()] = number;
        break;
      case 'start':
        if (name === 'ol' && number !== undefined) props.start = number;
        break;
      case 'open':
        if (name === 'details') props.open = true;
        break;
      case 'datetime':
        if (name === 'time') props.datetime = value;
        break;
    }
  }
  return props;
}

interface Frame {
  name: string;
  /** Undefined for a tag that is not drawn itself, `[]` or more for one that is. */
  element?: ElementToken | undefined;
  hidden: boolean;
  tokens: Token[];
}

/** For the `html` setting: draws the HTML in the text, without anything that can run. */
export function html(tokens: Token[]): Token[] {
  if (!tokens.some((token) => token.type === 'html')) return tokens;
  const root: Frame = { name: '', hidden: false, tokens: [] };
  const stack = [root];
  const top = () => stack.at(-1) ?? root;
  const push = (name: string, props?: Props) => {
    const { tokens, hidden } = top();
    if (!props) {
      stack.push({ name, hidden: hidden || dropped.has(name), tokens });
      return;
    }
    const element: ElementToken = { type: 'element', raw: '', name, props, tokens: [] };
    if (!hidden) tokens.push(element);
    stack.push({ name, element, hidden, tokens: element.tokens });
  };
  const add = (token: Token) => {
    if (!top().hidden) top().tokens.push(token);
  };
  const beforeBlock = (name: string) => {
    if (blocks.test(name) && top().name === 'p') stack.pop();
  };

  for (const token of tokens) {
    if (token.type !== 'html') {
      beforeBlock(token.type);
      add(token);
      continue;
    }
    for (const part of parse(token)) {
      if (part.kind === 'text') {
        // A browser leaves out the line break after <pre>.
        const first = top().name === 'pre' && !top().tokens.length;
        const text = first ? part.text.replace(/^\r?\n/, '') : part.text;
        if (noText.has(top().name) && !text.trim()) continue;
        add({ type: 'text', raw: text, text } satisfies Tokens.Text);
      } else if (part.kind === 'close') {
        const at = stack.findLastIndex((frame) => frame.name === part.name);
        if (at > 0) stack.length = at;
      } else {
        const { name, props, closed } = part;
        const hidden = top().hidden;
        if (hidden && closed) continue;
        beforeBlock(name);
        while (ends[name]?.includes(top().name)) stack.pop();
        // `<table><tr>`: the browser adds the body, so it is here too.
        if (name === 'tr' && top().name === 'table') push('tbody', {});
        const known =
          names.has(name) && (parents[name]?.includes(top().element ? top().name : '') ?? true);
        const drawn = known && (name !== 'a' || props.href) && (name !== 'img' || props.src);
        if (closed) {
          if (drawn) add({ type: 'element', raw: '', name, props, tokens: [] });
          else if (name === 'img' && props.alt) add({ type: 'text', raw: '', text: props.alt });
        } else push(name, drawn ? props : undefined);
      }
    }
  }
  return root.tokens;
}
