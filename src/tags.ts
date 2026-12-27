import type { RendererExtension, Token, TokenizerExtension, Tokens } from 'marked';

/** Options are data only. Each key enables a tag and lists the attributes to keep. */
export type TagRules = Readonly<Partial<Record<'stock' | 'reference', readonly string[]>>>;

export interface TagToken extends Tokens.Generic {
  type: 'tag';
  name: 'stock' | 'reference';
  attributes: Record<string, string>;
  text: string;
  done: boolean;
}

export function isTag(token: Token): token is TagToken {
  return token.type === 'tag';
}

const namePattern = /^<(stock|reference)(?=[\s/>])/i;
const attribute = /\s+([a-zA-Z:_][\w.:-]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?/y;

function whitelist(rules: TagRules) {
  const result = new Map<string, Set<string>>();
  for (const [name, values] of Object.entries(rules)) {
    if (name !== 'stock' && name !== 'reference') throw new TypeError('Unsupported tag name');
    if (!Array.isArray(values)) throw new TypeError('Expected an array of attribute names');
    const fields = new Set<string>();
    for (const key of values) {
      if (typeof key !== 'string' || !/^[a-zA-Z][\w.:-]*$/.test(key)) {
        throw new TypeError('Invalid attribute name');
      }
      fields.add(key.toLowerCase());
    }
    result.set(name, fields);
  }
  return result;
}

function tagOpener(rules: TagRules) {
  // Copy the allowlist once. A caller changing an array later cannot
  // change the grammar of an already running stream.
  const names = whitelist(rules);
  return (src: string): (Pick<TagToken, 'name' | 'attributes'> & { end: number }) | undefined => {
    if (src[0] !== '<') return;
    const match = namePattern.exec(src);
    if (!match) return;
    const name = match[1]?.toLowerCase();
    if (name !== 'stock' && name !== 'reference') return;
    const allowed = names.get(name);
    if (!allowed) return;
    const attributes: Record<string, string> = {};
    let end = match[0].length;
    attribute.lastIndex = end;
    for (let part = attribute.exec(src); part; part = attribute.exec(src)) {
      end = attribute.lastIndex;
      const field = part[1]?.toLowerCase();
      if (field && allowed.has(field) && !Object.hasOwn(attributes, field)) {
        attributes[field] = part[2] ?? part[3] ?? part[4] ?? '';
      }
    }
    while (/\s/.test(src.charAt(end))) end++;
    if (src[end] !== '>') return;
    return { name, attributes, end: end + 1 };
  };
}

// Only run at Marked's current inline position. Fences and indented
// code never enqueue inline work, and a code span consumes its own tags.
export function tagExtension(rules: TagRules): TokenizerExtension & RendererExtension {
  const opening = tagOpener(rules);
  const closing = { stock: /<\/stock\s*>/gi, reference: /<\/reference\s*>/gi };
  return {
    name: 'tag',
    level: 'inline',
    tokenizer(src): TagToken | undefined {
      // Marked also keeps a raw context inside inline code/pre/script.
      // A pending literal tag must not swallow the closing HTML tag.
      if (this.lexer.state.inRawBlock) return;
      const start = opening(src);
      if (!start) return;
      const { name, attributes, end } = start;
      const close = closing[name];
      close.lastIndex = end;
      const hit = close.exec(src);
      return {
        type: 'tag',
        name,
        attributes,
        done: !!hit,
        raw: hit ? src.slice(0, close.lastIndex) : src,
        text: src.slice(end, hit?.index),
      };
    },
    renderer(token) {
      if (!isTag(token)) return false;
      // HTML consumers see literal text. Attributes are data, never markup.
      return token.text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
    },
  };
}
