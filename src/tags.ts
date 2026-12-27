import {
  Lexer,
  type RendererExtension,
  type Token,
  type TokenizerExtension,
  type Tokens,
} from 'marked';

export interface TagRule {
  readonly attributes?: readonly string[];
}

export type TagRules = Readonly<Record<string, TagRule>>;

export interface TagToken extends Tokens.Generic {
  type: 'tag';
  name: string;
  attributes: Record<string, string>;
  text: string;
  done: boolean;
}

export function isTag(token: Token): token is TagToken {
  return token.type === 'tag';
}

const namePattern = /^<([a-z][a-z0-9_-]*)(?=[\s/>])/i;
const attribute = /\s+([a-zA-Z:_][\w.:-]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+)))?/y;

interface Definition {
  name: string;
  fields: Set<string>;
  closing: RegExp;
}

/** Copy only data. A running stream's grammar never depends on mutable user options. */
function declarations(rules: TagRules) {
  const names = new Map<string, Definition>();
  for (const [name, rule] of Object.entries(rules)) {
    const key = name.toLowerCase();
    // Type 1 and 6 HTML blocks can interrupt a paragraph. Type 7 only
    // matches standalone tags, so adding prose distinguishes them.
    if (!/^[a-z][a-z0-9_-]*$/i.test(name) || Lexer.rules.block.gfm.html.test(`<${name}>x`))
      throw new TypeError(`Invalid or reserved tag name: ${name}`);
    if (names.has(key)) throw new TypeError(`Duplicate tag name: ${name}`);
    if (
      !rule ||
      typeof rule !== 'object' ||
      Array.isArray(rule) ||
      Object.keys(rule).some((k) => k !== 'attributes')
    )
      throw new TypeError('Expected a literal tag declaration');
    const fields = new Set<string>();
    const attrs = rule.attributes ?? [];
    if (!Array.isArray(attrs)) throw new TypeError('Expected an array of attribute names');
    for (const field of attrs) {
      if (typeof field !== 'string' || !/^[a-zA-Z][\w.:-]*$/.test(field))
        throw new TypeError('Invalid attribute name');
      fields.add(field.toLowerCase());
    }
    names.set(key, { name, fields, closing: new RegExp(`</${name}\\s*>`, 'gi') });
  }
  return names;
}

// A code opener or HTML comment in a neighbouring cell has no scope
// here. Only a declared tag can itself protect an unescaped separator.
function crossesColumn(raw: string) {
  return /(?:^|[^\\])(?:\\\\)*\|/.test(raw.slice(0, raw.indexOf('<', 1)));
}

export class TagGrammar {
  readonly names: Map<string, Definition>;
  constructor(rules: TagRules) {
    this.names = declarations(rules);
  }

  read(src: string): TagToken | undefined {
    if (src[0] !== '<') return;
    const match = namePattern.exec(src);
    if (!match?.[1]) return;
    const rule = this.names.get(match[1].toLowerCase());
    if (!rule) return;
    const attributes: Record<string, string> = {};
    let end = match[0].length;
    attribute.lastIndex = end;
    for (let part = attribute.exec(src); part; part = attribute.exec(src)) {
      end = attribute.lastIndex;
      const field = part[1]?.toLowerCase();
      if (field && rule.fields.has(field) && !Object.hasOwn(attributes, field))
        attributes[field] = part[2] ?? part[3] ?? part[4] ?? '';
    }
    while (/\s/.test(src.charAt(end))) end++;
    if (src.startsWith('/>', end)) {
      return {
        type: 'tag',
        name: rule.name,
        attributes,
        done: true,
        raw: src.slice(0, end + 2),
        text: '',
      };
    }
    if (src[end] !== '>') return;
    end++;
    const close = rule.closing;
    close.lastIndex = end;
    const hit = close.exec(src);
    return {
      type: 'tag',
      name: rule.name,
      attributes,
      done: !!hit,
      raw: hit ? src.slice(0, close.lastIndex) : src,
      text: src.slice(end, hit?.index),
    };
  }

  // Tags are literal only outside code spans, comments, escapes and
  // attributes of an enclosing HTML element.
  *spans(src: string, table = false) {
    const inline = Lexer.rules.inline.gfm;
    const start = /[<\\`]/g;
    for (let hit = start.exec(src); hit; hit = start.exec(src)) {
      const offset = hit.index;
      const rest = src.slice(offset);
      if (hit[0] === '\\') {
        start.lastIndex++;
        continue;
      }
      if (hit[0] === '`') {
        const code = inline.code.exec(rest);
        if (table && code && crossesColumn(code[0])) continue;
        start.lastIndex = offset + (code?.[0].length ?? /^`+/.exec(rest)?.[0].length ?? 1);
        continue;
      }
      const tag = this.read(rest);
      if (tag) {
        yield { offset, tag };
        start.lastIndex = offset + tag.raw.length;
        continue;
      }
      const html = inline.tag.exec(rest);
      if (html && !(table && crossesColumn(html[0]))) start.lastIndex = offset + html[0].length;
    }
  }
}

export function tagExtension(grammar: TagGrammar): TokenizerExtension & RendererExtension {
  return {
    name: 'tag',
    level: 'inline',
    tokenizer(src) {
      return grammar.read(src);
    },
    renderer(token) {
      if (!isTag(token)) return false;
      return token.text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
    },
  };
}
