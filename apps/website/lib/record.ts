import { Lexer } from 'marked';
import { createIncrementalLexer, type MarkdownOptions } from 'deltadown';

/** What one write read. Offsets count the UTF-16 units of the text so far. */
export interface Write {
  /** Where the new text starts. */
  start: number;
  /** Length of the text after this write. */
  end: number;
  /** The new text and everything Marked was given again, in order and without overlaps. */
  read: [from: number, to: number][];
}

type Method = 'lex' | 'blockTokens' | 'inlineTokens';
let given: string[] | undefined;
let depth = 0;

// The library does not say which text it hands to Marked, so listen at Marked's
// entry points. Only the outermost call counts, the others work on parts of it.
for (const name of ['lex', 'blockTokens', 'inlineTokens'] satisfies Method[]) {
  // eslint-disable-next-line @typescript-eslint/unbound-method -- It is called with `apply`.
  const original = Lexer.prototype[name] as (this: Lexer, ...args: unknown[]) => unknown;
  Object.assign(Lexer.prototype, {
    [name](this: Lexer, ...args: unknown[]) {
      if (!given) return original.apply(this, args);
      if (!depth) given.push(String(args[0]));
      depth++;
      try {
        return original.apply(this, args);
      } finally {
        depth--;
      }
    },
  });
}

/** Cuts a text into pieces of equal length without splitting a surrogate pair. */
export function pieces(text: string, size: number): string[] {
  const result: string[] = [];
  for (let from = 0; from < text.length; ) {
    let to = Math.min(from + size, text.length);
    if (/[\uD800-\uDBFF]/.test(text.charAt(to - 1)) && to < text.length) to++;
    result.push(text.slice(from, to));
    from = to;
  }
  return result;
}

function union(ranges: [number, number][]): [number, number][] {
  const result: [number, number][] = [];
  for (const [from, to] of ranges.sort((a, b) => a[0] - b[0])) {
    const last = result.at(-1);
    if (last && from <= last[1]) last[1] = Math.max(last[1], to);
    else result.push([from, to]);
  }
  return result;
}

/** Streams the chunks through the library and notes what each write reads. */
export function record(chunks: string[], options?: MarkdownOptions): Write[] {
  const stream = createIncrementalLexer(options);
  const writes: Write[] = [];
  let text = '';
  for (const chunk of chunks) {
    const start = text.length;
    text += chunk;
    given = [];
    try {
      stream.write(chunk);
      const ranges = given.map((part): [number, number] => {
        // Marked can get a list or quote without its markers. Count that as the end of the text.
        const at = text.lastIndexOf(part);
        const from = at < 0 ? Math.max(0, text.length - part.length) : at;
        return [from, from + part.length];
      });
      writes.push({ start, end: text.length, read: union([...ranges, [start, text.length]]) });
    } finally {
      given = undefined;
    }
  }
  return writes;
}

export const units = ({ read }: Write) => read.reduce((sum, [from, to]) => sum + to - from, 0);
