import {
  Lexer,
  type RendererExtension,
  type Token,
  type TokenizerExtension,
  type Tokens,
  type TokensList,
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
const attribute = /\s+([a-zA-Z:_][\w.:-]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|((?!['"])[^\s>]+)))?/y;

export interface PendingTag extends Tokens.Text {
  pending: true;
}

export function isPendingTag(token: Token): token is PendingTag {
  return token.type === 'text' && 'pending' in token && token.pending === true;
}

/** A tag at the very end of the input that a later write can complete. */
export function isOpenTag(token: Token | undefined): boolean {
  return !!token && (isPendingTag(token) || (isTag(token) && !token.done));
}

interface Definition {
  name: string;
  fields: Set<string>;
  closing: RegExp;
  opening: RegExp;
}

/** Copy only data. A running stream's grammar never depends on mutable user options. */
function declarations(rules: TagRules) {
  const names = new Map<string, Definition>();
  for (const [name, rule] of Object.entries<unknown>(rules)) {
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
    const attrs = (rule as TagRules[string]).attributes ?? [];
    if (!Array.isArray(attrs)) throw new TypeError('Expected an array of attribute names');
    for (const field of attrs) {
      if (typeof field !== 'string' || !/^[a-zA-Z][\w.:-]*$/.test(field))
        throw new TypeError('Invalid attribute name');
      fields.add(field.toLowerCase());
    }
    names.set(key, {
      name,
      fields,
      opening: new RegExp(`<${name}(?=[\\s/>])`, 'gi'),
      closing: new RegExp(`</${name}\\s*>`, 'gi'),
    });
  }
  return names;
}

// A code opener or HTML comment in a neighbouring cell has no scope
// here. Only a declared tag can itself protect an unescaped separator.
function protectedWidth(raw: string, table: boolean) {
  if (!table) return raw.length;
  const boundary = /(?:^|[^\\])(?:\\\\)*\|/.exec(raw);
  return boundary ? boundary.index + boundary[0].length : raw.length;
}

export class TagGrammar {
  readonly names: Map<string, Definition>;
  private readonly inert: RegExp;
  constructor(rules: TagRules) {
    this.names = declarations(rules);
    // Declared names never open an HTML block inside a paragraph, and
    // neither does a comparison. The start of a name at the very end is
    // still text, except for the four names that interrupt even there.
    const names = Array.from(this.names.keys()).join('|');
    this.inert = new RegExp(
      `<(?:(?=[\\s\\d])|/?(?:${names})(?=[\\s/>])|(?!(?:script|pre|style|textarea)$)/?[a-z0-9_-]*$)`,
      'gi',
    );
  }

  /** Hide every '<' that is no HTML yet. Check a name at the very end again with the next write. */
  maskNames(text: string): string {
    return text.includes('<') ? text.replace(this.inert, 'x') : text;
  }

  readonly active = new WeakSet<TokensList>();

  // Return a separate text token only while this suffix could still
  // become an opener. Keep raw visible to non-streaming consumers.
  private pending(src: string): PendingTag | undefined {
    const name = /^<([a-z][a-z0-9_-]*)/i.exec(src)?.[1]?.toLowerCase();
    if (!name) return;
    if (src.length === name.length + 1) {
      if (!Array.from(this.names.keys()).some((key) => key.startsWith(name))) return;
    } else {
      if (!this.names.has(name) || !/[\s/]/.test(src.charAt(name.length + 1))) return;
      // Check actual continuations of the same opener grammar. This
      // rejects impossible prefixes such as <stock /bad immediately.
      const incomplete = ['>', '">', "'>", 'x>'].some((suffix) => {
        const candidate = src + suffix;
        const open = this.opener(candidate);
        return (
          open &&
          (open.end === candidate.length - 1 ||
            (open.end === candidate.length - 2 && candidate.endsWith('/>')))
        );
      });
      if (!incomplete) return;
    }
    return { type: 'text', pending: true, raw: src, text: src };
  }

  read(src: string, live = true): TagToken | PendingTag | undefined {
    if (!src.startsWith('<')) return;
    return this.literal(src, live) ?? (live ? this.pending(src) : undefined);
  }

  private opener(src: string) {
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
    if (src[end] !== '>' && !src.startsWith('/>', end)) return;
    return { rule, attributes, end };
  }

  private literal(src: string, live: boolean): TagToken | undefined {
    const open = this.opener(src);
    if (!open) return;
    const { rule, attributes } = open;
    let { end } = open;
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
    end++;
    const close = rule.closing;
    close.lastIndex = end;
    const hit = close.exec(src);
    if (!hit && !live) return;
    let text = src.slice(end, hit?.index);
    rule.opening.lastIndex = 0;
    for (let next = rule.opening.exec(text); next; next = rule.opening.exec(text)) {
      if (this.opener(src.slice(end + next.index))) return;
    }
    if (!hit) {
      const at = text.lastIndexOf('<');
      if (at >= 0) {
        const suffix = text.slice(at);
        const part = suffix.toLowerCase();
        const expected = `</${rule.name.toLowerCase()}`;
        if (
          /^<\/?[a-z0-9_-]*\s*$/i.test(suffix) &&
          (`${expected}>`.startsWith(part) ||
            (part.startsWith(expected) && !part.slice(expected.length).trim()))
        )
          text = text.slice(0, at);
      }
    }
    return {
      type: 'tag',
      name: rule.name,
      attributes,
      done: !!hit,
      raw: hit ? src.slice(0, close.lastIndex) : src,
      text,
    };
  }

  // Tags are literal only outside code spans, comments, escapes and
  // attributes of an enclosing HTML element.
  *spans(src: string, table = false, live = false) {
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

        start.lastIndex =
          offset + (code ? protectedWidth(code[0], table) : (/^`+/.exec(rest)?.[0].length ?? 1));
        continue;
      }
      const tag = this.read(rest, live);
      if (tag) {
        yield { offset, tag };
        start.lastIndex = offset + tag.raw.length;
        continue;
      }
      const html = inline.tag.exec(rest);
      if (html) start.lastIndex = offset + protectedWidth(html[0], table);
    }
  }
}

export function tagExtension(grammar: TagGrammar): TokenizerExtension & RendererExtension {
  return {
    name: 'tag',
    level: 'inline',
    tokenizer(src) {
      // Underscores are valid in declared names but not HTML tag names.
      // Preserve standalone closers as the same inline HTML token shape.
      if (src.startsWith('</')) {
        const close = /^<\/([a-z][a-z0-9_-]*)\s*>/i.exec(src);
        if (close?.[1]?.includes('_') && grammar.names.has(close[1].toLowerCase())) {
          const { inLink, inRawBlock } = this.lexer.state;
          return { type: 'html', raw: close[0], text: close[0], block: false, inLink, inRawBlock };
        }
      }
      if (grammar.active.has(this.lexer.tokens)) return;
      return grammar.read(src);
    },
    renderer(token) {
      if (!isTag(token)) return false;
      return token.text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
    },
  };
}
