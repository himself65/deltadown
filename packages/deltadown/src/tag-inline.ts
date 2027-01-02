import {
  Lexer,
  type MarkedOptions,
  type Token,
  type TokenizerObject,
  type TokensList,
} from 'marked';
import { isToken } from './snapshot.js';
import { BlockLexer, plainSpan } from './spans.js';
import { openLeaf, trailingBreaks } from './tag-context.js';
import type { TagGrammar } from './tags.js';

type Inline = (src: string, tokens?: Token[]) => Token[];

// In an empty, neutral job a line of literal gaps and declared tags
// already has its final shape. Check each gap before reading a tag:
// escapes, code, HTML and unresolved delimiters need the masked parser.
// Build privately so a late rejection leaves the queued job untouched.
export function flatTags(grammar: TagGrammar, src: string, live: boolean): Token[] | undefined {
  if (/[\r\n]/.test(src)) return;
  const spans: Token[] = [];
  let from = 0;
  while (from < src.length) {
    const at = src.indexOf('<', from);
    if (at !== from) {
      const gap = plainSpan(at < 0 ? src.slice(from) : src.slice(from, at));
      if (!gap) return;
      spans.push(gap);
      if (at < 0) break;
    }
    const tag = grammar.read(src.slice(at), live);
    if (!tag) return;
    spans.push(tag);
    from = at + tag.raw.length;
  }
  return spans;
}

// Marked resolves the boundaries of emphasis and links before recursively
// tokenizing their contents. Supply one neutral inline HTML atom per tag
// so delimiters in literal data never participate in that outer match.
export function projectTags(
  grammar: TagGrammar,
  root: TokensList,
  inline: Inline,
  src: string,
  live: boolean,
  tokens?: Token[],
): Token[] {
  if (!src.includes('<')) return inline(src, tokens);
  const atoms = new Map<string, Token>();
  // Alphanumeric names cannot be synthesized by Markdown punctuation escapes.
  let key = 'miq';
  const folded = src.includes('[') ? src.toLowerCase().toUpperCase().toLowerCase() : src;
  while (folded.includes(key)) key += 'x';
  let masked = '',
    start = 0;
  for (const { offset, tag } of grammar.spans(src, false, live)) {
    const atom = `<${key}${String(atoms.size)}>`;
    atoms.set(atom, tag);
    masked += src.slice(start, offset) + atom;
    start = offset + tag.raw.length;
  }
  if (!atoms.size) return inline(src, tokens);
  const begin = tokens?.length ?? 0;
  const marker = new RegExp(`<${key}\\d+>`, 'g');
  const original = (raw: string) => raw.replace(marker, (match) => atoms.get(match)?.raw ?? match);
  const links = root.links;
  // A reference label containing an atom must look up its literal
  // spelling. Never expose synthetic aliases in the returned links.
  function lookup(label: string | symbol) {
    return typeof label === 'string' && label.includes(key)
      ? original(label).replace(/\s+/g, ' ').trim().toLowerCase().toUpperCase().toLowerCase()
      : label;
  }
  if (src.includes('[') && Object.keys(links).length) {
    root.links = new Proxy(links, {
      get: (dict, label) => Reflect.get(dict, lookup(label)) as unknown,
      getOwnPropertyDescriptor: (dict, label) =>
        Reflect.getOwnPropertyDescriptor(dict, lookup(label)),
    });
  }
  let result: Token[];
  try {
    result = inline(masked + src.slice(start), tokens);
  } finally {
    root.links = links;
  }
  function restore(children: Token[], first = 0) {
    for (let i = first; i < children.length; i++) {
      const token = children[i];
      if (!token?.raw.includes(key)) continue;
      const value = atoms.get(token.raw);
      if (value && isToken(token, 'html')) {
        children[i] = value;
        continue;
      }
      const maskedRaw = token.raw;
      token.raw = original(maskedRaw);
      if ('text' in token && typeof token.text === 'string') token.text = original(token.text);
      if (isToken(token, 'link') || isToken(token, 'image')) {
        // An inline destination in angle brackets loses its brackets.
        if (maskedRaw.endsWith(')')) {
          token.href = atoms.get(`<${token.href}>`)?.raw ?? original(token.href);
          if (token.title) token.title = original(token.title);
        }
      }
      if ('tokens' in token && token.tokens) restore(token.tokens);
    }
  }
  restore(result, begin);
  return result;
}

// Marked looks for blank lines before any other block, so this rule runs
// at the start of each new lexer. This covers Marked.lexer(), which
// bypasses provideLexer. A block extension would do so too, but with one
// Marked does not restore the tabs of fenced code in list items. Install
// only on this lexer, leaving its prototype and other streams untouched.
// Inline text that another block extension reads before this rule has run
// gets no mask.
export function tagContext(grammar: TagGrammar): TokenizerObject['space'] {
  const ends = new WeakMap<object, { blocks: number; rest: string }>();
  return function (src) {
    const { lexer } = this;
    const { tokens } = lexer;
    const end = ends.get(lexer) ?? { blocks: -1, rest: '' };
    // Keep the text from the last root block on, because it shows how the
    // whole text ends. The very first call can have less than that: another
    // block extension may read the content of a container before Marked
    // comes to this rule. A blank rest may have lost a line end to the block
    // before it, so it only counts if it has two. Stop at the second one, or
    // many blank paragraphs would be read again for each of them.
    if (end.blocks < tokens.length && /\S|\n\s*?\n/.test(src)) {
      end.blocks = tokens.length;
      end.rest = src;
    }
    if (grammar.active.has(tokens)) return false;
    grammar.active.add(tokens);
    ends.set(lexer, end);
    const inline = lexer.inlineTokens.bind(lexer);
    let leaf: Token[] | undefined;
    lexer.inlineTokens = (text, job) => {
      // Recursive emphasis and link jobs already contain masked text.
      if (!job || !text.includes('<')) return inline(text, job);
      leaf ??= openLeaf(tokens, trailingBreaks(end.rest)) ?? [];
      // Keep public one-shot extensions composable with other tokenizers.
      if (
        lexer instanceof BlockLexer &&
        !job.length &&
        !lexer.state.inLink &&
        !lexer.state.inRawBlock
      ) {
        const spans = flatTags(grammar, text, job === leaf);
        if (spans) {
          for (const span of spans) job.push(span);
          lexer.spanJobs++;
          return job;
        }
      }
      return projectTags(grammar, tokens, inline, text, job === leaf, job);
    };
    return false;
  };
}

export function inlineReader<P, R>(
  grammar: TagGrammar,
  src: string,
  options?: MarkedOptions<P, R>,
) {
  const lexer = new Lexer(options);
  grammar.active.add(lexer.tokens);
  return projectTags(grammar, lexer.tokens, lexer.inlineTokens.bind(lexer), src, true);
}
