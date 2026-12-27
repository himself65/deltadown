import { decodeNamedCharacterReference } from 'decode-named-character-reference';
import type { Token, Tokens } from 'marked';

/** The attributes of an element, by their names in HTML. `true` is an attribute without a value. */
export type Props = Record<string, string | number | true>;

/** An element that `html` found in HTML. */
export interface ElementToken extends Tokens.Generic {
  type: 'element';
  name: string;
  props: Props;
  tokens: Token[];
}

/** The text of tokens, without marks. */
export const plain = (tokens: Token[]): string =>
  tokens
    .map((t) =>
      'tokens' in t && t.tokens
        ? plain(t.tokens)
        : 'text' in t
          ? decode((t as Tokens.Text).text)
          : '',
    )
    .join('');

/** Indented code ends with the text after it, and a fence with another fence. */
export function isClosed({ raw }: Tokens.Code): boolean {
  const fence = /^ {0,3}(`{3,}|~{3,})/.exec(raw)?.[1];
  if (!fence) return true;
  let end = raw.length;
  while (raw.charAt(end - 1) === '\n') end--;
  const start = raw.lastIndexOf('\n', end - 1) + 1;
  const last = start ? raw.slice(start, end).trim() : '';
  return last.length >= fence.length && !last.replaceAll(fence.charAt(0), '');
}

/** http, https, mailto, tel, and addresses without a protocol. */
export const safe = /^(?:(?:https?|mailto|tel):|[^:/?#]*(?:[/?#]|$))/i;

// Marked leaves entities to the browser. A text node shows it as it is.
export function decode(text: string): string {
  if (!text.includes('&')) return text;
  return text.replace(
    /&(?:#(\d{1,7})|#x([\da-f]{1,6})|([a-z][a-z\d]*));/gi,
    (all, dec?: string, hex?: string, name?: string) => {
      if (name) return decodeNamedCharacterReference(name) || all;
      const code = dec ? Number(dec) : Number.parseInt(hex ?? '', 16);
      const valid = code > 0 && code <= 0x10ffff && (code < 0xd800 || code > 0xdfff);
      return valid ? String.fromCodePoint(code) : '\ufffd';
    },
  );
}

/** The language and the rest of the line after the fence, and the text without the last line break. */
export function readCode(token: Tokens.Code) {
  const [, language = '', meta = ''] = /^(\S*)\s*(.*)/.exec(decode(token.lang ?? '')) ?? [];
  return { code: token.text.replace(/\n$/, ''), language, meta };
}
