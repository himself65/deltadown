import type { MarkedExtension, MarkedOptions, TokensList } from 'marked';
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

/** The grammar without formulas and footnotes, and how to write both as HTML. */
export function syntaxExtension(options: MarkdownOptions): MarkedExtension {
  const { extension } = compileGrammar(options);
  return {
    ...extension,
    extensions: [
      ...(extension.extensions ?? []),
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
  let source = '';
  let failed = false;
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
    fixed = rest = '';
    carriage = false;
  }

  function rewrite(chunk: string): string {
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
    if (failed) return replace(source + chunk);
    // An error leaves this set, so that the next call starts again with the complete text.
    failed = true;
    source += chunk;
    const next = rewriter.write(rewrite(chunk));
    const [before, text] = [rest, next.fixed + next.rest];
    const start = fixed;
    fixed += next.fixed;
    rest = next.rest;
    const tokens = show(
      text.startsWith(before)
        ? stream.write(text.slice(before.length))
        : stream.update(start + text),
    );
    failed = false;
    return tokens;
  }

  function update(input: string): TokensList {
    if (typeof input !== 'string') throw new TypeError('Expected a string snapshot');
    if (failed || !hasPrefix(input, source)) return replace(input);
    return write(input.slice(source.length));
  }

  function replace(input: string): TokensList {
    const retry = failed;
    failed = true;
    source = input;
    clear(rewriter.atoms.slice());
    // The stream can have stopped halfway too, between the old text and the new one.
    if (retry) stream.reset();
    ({ fixed, rest } = rewriter.write(rewrite(input)));
    const tokens = show(stream.update(fixed + rest));
    failed = false;
    return tokens;
  }

  function reset(): void {
    failed = true;
    source = '';
    clear([]);
    stream.reset();
    inner = snapshot = stream.end();
    failed = false;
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
