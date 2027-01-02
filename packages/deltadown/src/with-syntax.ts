import type {
  MarkedExtension,
  MarkedOptions,
  Parser,
  RendererExtension,
  Token,
  TokensList,
} from 'marked';
import {
  type Atom,
  isFootnote,
  isFootnoteReference,
  isMath,
  type MathToken,
  Restorer,
} from './atoms.js';
import { compileGrammar, type MarkdownOptions } from './grammar.js';
import { extensionFor } from './hook.js';
import { hasPrefix, withLinks } from './snapshot.js';
import { Rewriter, type Syntax } from './syntax.js';
import type { IncrementalLexer } from './types.js';

export function syntaxOf({ math, footnotes }: MarkdownOptions): Syntax | undefined {
  if (!math && !footnotes) return;
  const singleDollar = typeof math === 'object' && !!math.singleDollar;
  return { math: !!math, singleDollar, footnotes: !!footnotes };
}

const escapeHtml = (text: string) =>
  text.replace(/[&<>"]/g, (char) => `&#${String(char.charCodeAt(0))};`);

/** A formula without its marks, and nothing for the mark of a note: the same text as in a view. */
function asText(tokens: Token[]): Token[] {
  return tokens.flatMap((token): Token[] => {
    if (isFootnoteReference(token)) return [];
    return [isMath(token) ? { type: 'text', raw: token.raw, text: token.text } : token];
  });
}

/**
 * For text without HTML, such as the `alt` of an image, a renderer gives `parseInline` a text
 * renderer. Marked still calls the renderer of an extension then, and does not tell it. So this
 * gives Marked text in place of formulas and notes.
 */
const parseInline: Parser['parseInline'] = function (this: Parser, tokens, renderer) {
  // The class is from the parser, because an application can have a Marked of its own.
  const plain = renderer instanceof this.textRenderer.constructor;
  const prototype = Object.getPrototypeOf(this) as Parser;
  return prototype.parseInline.call(this, plain ? asText(tokens) : tokens, renderer);
};

/**
 * Marked calls this before the renderer of such a token, whoever that is from. So the parser, which
 * belongs to one call of Marked, is ready when that renderer asks for text.
 */
const beforeRenderer = (name: string): RendererExtension => ({
  name,
  renderer() {
    if (!Object.hasOwn(this.parser, 'parseInline')) this.parser.parseInline = parseInline;
    return false;
  },
});

/**
 * The renderers of Marked only ask for text in an image, but one of an application can do so
 * anywhere, such as in a heading for its `id`. These are the blocks with text in them, and each one
 * comes before all that is inside of it. The extension of a stream does not need them, because it
 * leaves everything to Marked when an application has renderers.
 */
export const beforeBlocks = ['blockquote', 'heading', 'list', 'paragraph', 'table'].map(
  beforeRenderer,
);

/** The grammar without formulas and footnotes, and how to write both as HTML. */
export function syntaxExtension(options: MarkdownOptions): MarkedExtension {
  const { extension } = compileGrammar(options);
  return {
    ...extension,
    extensions: [
      ...(extension.extensions ?? []),
      beforeRenderer('image'),
      {
        name: 'math',
        // The classes that rehype-katex and others look for.
        renderer(token) {
          if (!isMath(token)) return false;
          const { display, text }: MathToken = token;
          const code = `<code class="language-math math-${display ? 'display' : 'inline'}">${escapeHtml(text)}</code>`;
          return display ? `<pre>${code}</pre>\n` : code;
        },
      },
      {
        name: 'footnoteReference',
        renderer(token) {
          if (!isFootnoteReference(token)) return false;
          return `<sup><a href="#fn-${String(token.number)}">${String(token.number)}</a></sup>`;
        },
      },
      {
        name: 'footnote',
        renderer(token) {
          if (!isFootnote(token)) return false;
          const { number, tokens } = token;
          return `<div class="footnote" id="fn-${String(number)}"><sup>${String(number)}</sup>\n${this.parser.parse(tokens)}</div>\n`;
        },
      },
    ],
  };
}

/** Adds formulas and footnotes to a stream that does not know them. */
export function withSyntax(
  stream: IncrementalLexer,
  syntax: Syntax,
  options: MarkedOptions,
  createNote: () => IncrementalLexer,
): IncrementalLexer {
  const restorer = new Restorer();
  let rewriter: Rewriter;
  let source: string;
  let carriage: boolean;
  /** The text that the stream has: a part that is final, and one that can change. */
  let fixed: string;
  let rest: string;
  let inner: TokensList;
  let snapshot: TokensList;

  function clear(atoms: Atom[]): void {
    const notes = new Map<number, IncrementalLexer>();
    rewriter = new Rewriter(syntax, atoms, (index, text) => {
      let note = notes.get(index);
      if (!note) {
        note = createNote();
        notes.set(index, note);
      }
      return note.update(text);
    });
    restorer.atoms = atoms;
    source = fixed = rest = '';
    carriage = false;
  }

  function rewrite(chunk: string): string {
    source += chunk;
    if (!chunk) return chunk;
    const skip = carriage && chunk.startsWith('\n');
    carriage = chunk.endsWith('\r');
    if (skip) chunk = chunk.slice(1);
    return chunk.includes('\r') ? chunk.replace(/\r\n?/g, '\n') : chunk;
  }

  function show(tokens: TokensList): TokensList {
    // An open formula can grow while its placeholder stays the same.
    const next = restorer.list(tokens);
    if (next === tokens) snapshot = tokens;
    else if (tokens !== inner || next.length !== snapshot.length || next.some(changed))
      snapshot = withLinks(next, tokens.links);
    inner = tokens;
    return snapshot;
  }
  const changed = (token: unknown, i: number) => token !== snapshot[i];

  function write(chunk: string): TokensList {
    if (typeof chunk !== 'string') throw new TypeError('Expected a string chunk');
    const next = rewriter.write(rewrite(chunk));
    const [before, text] = [rest, next.fixed + next.rest];
    const start = fixed;
    fixed += next.fixed;
    rest = next.rest;
    return show(
      text.startsWith(before)
        ? stream.write(text.slice(before.length))
        : stream.update(start + text),
    );
  }

  function update(input: string): TokensList {
    if (typeof input !== 'string') throw new TypeError('Expected a string snapshot');
    if (hasPrefix(input, source)) return write(input.slice(source.length));
    clear(rewriter.atoms.slice());
    ({ fixed, rest } = rewriter.write(rewrite(input)));
    return show(stream.update(fixed + rest));
  }

  function reset(): void {
    clear([]);
    stream.reset();
    inner = snapshot = stream.end();
  }

  clear([]);
  inner = snapshot = stream.end();
  return {
    incremental: stream.incremental,
    write,
    update,
    reset,
    end: () => snapshot,
    get stats() {
      return stream.stats;
    },
    extension: extensionFor(
      update,
      stream.incremental ? () => undefined : undefined,
      () => options,
    ),
  };
}
