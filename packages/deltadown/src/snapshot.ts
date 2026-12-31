import type { Links, MarkedToken, Token, Tokens, TokensList } from 'marked';

// Marked also allows custom token types with arbitrary properties. Only
// stock tokens reach this module because the hook delegates extensions.
export function isToken<T extends MarkedToken['type']>(
  token: Token | undefined,
  type: T,
): token is Extract<MarkedToken, { type: T }> {
  return token?.type === type;
}

/** A block of prose. An item calls it text, unless its list is loose. */
export type Prose = Tokens.Paragraph | (Tokens.Text & { tokens: Token[] });

export function isProse(token: Token | undefined): token is Prose {
  return isToken(token, 'paragraph') || (isToken(token, 'text') && !!token.tokens);
}

/** Marked keeps links in an object without a prototype. */
export const noLinks = (): Links => Object.create(null) as Links;

export function withLinks(tokens: Token[], links: Links): TokensList {
  attachLinks(tokens, links);
  return tokens;
}

function attachLinks(
  tokens: Token[] & { links?: Links },
  links: Links,
): asserts tokens is TokensList {
  tokens.links = links;
}

// Updates usually share the entire previous source. On V8, equality on a
// temporary slice is faster than startsWith for these long matches.
// Compare the raw UTF-16 strings, including a possible final CR or high surrogate.
export function hasPrefix(input: string, previous: string): boolean {
  // oxlint-disable-next-line typescript/prefer-string-starts-ends-with -- Avoid the long startsWith scan on V8.
  return input.length >= previous.length && input.slice(0, previous.length) === previous;
}

/** A substring keeps its whole parent alive in V8. Copy text that outlives this write. */
export function detach(text: string): string {
  return ` ${text}`.slice(1);
}

export function appendPrefix(
  previous: TokensList,
  count: number,
  suffix: TokensList,
  closed?: Prose | Tokens.Code,
): TokensList {
  if (!count && !closed) return suffix;
  if (!closed && suffix.length === 1 && suffix[0]) {
    // Replace the provisional block without growing a sliced prefix.
    const list = previous.slice(0, count + 1);
    list[count] = suffix[0];
    return withLinks(list, suffix.links);
  }
  const list = previous.slice(0, count);
  if (closed) list.push(closed, { type: 'space', raw: '\n\n' });
  for (const token of suffix) list.push(token);
  return withLinks(list, suffix.links);
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null;
}

// A tentative block can keep its raw text and type while Marked changes
// its payload (e.g. an indent before a new table delimiter). Compare the
// entire data tree before restoring tentative identities.
export function equal(a: unknown, b: unknown, depth = 0): boolean {
  if (a === b) return true;
  // Reuse is optional. Avoid a second unbounded call stack after parsing
  // deeply nested quotes.
  if (depth >= 128 || !isObject(a) || !isObject(b)) return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  const keys = Object.keys(a);
  return (
    keys.length === Object.keys(b).length &&
    keys.every((k) => Object.hasOwn(b, k) && equal(a[k], b[k], depth + 1))
  );
}

/** Reconcile a newly lexed suffix with older tentative tokens, up to the first change. */
export function retain(previous: TokensList, count: number, suffix: TokensList): void {
  for (let i = 0; i < suffix.length; i++) {
    const old = previous[count + i];
    const token = suffix[i];
    if (!token || old?.type !== token.type) return;
    if (old.raw === token.raw && equal(old, token)) {
      suffix[i] = old;
      continue;
    }
    if (isToken(token, 'table') && isToken(old, 'table')) {
      // extendTable has already reconciled rows when it shares the header.
      if (token.header === old.header || !equal(token.header, old.header)) return;
      token.header = old.header;
      token.align = old.align;
      for (let row = 0; row < token.rows.length; row++) {
        const before = old.rows[row];
        if (!before || !equal(before, token.rows[row])) break;
        token.rows[row] = before;
      }
    }
    return;
  }
}
