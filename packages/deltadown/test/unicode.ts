// The classes of Unicode in the JavaScript engine, for the Lean model of Marked.

const codes = (text: string) => text.split('').map((unit) => unit.charCodeAt(0));

/** How Marked changes the case of a label. It keeps the dotless i. */
export const fold = (c: string) => (c === 'ı' ? c : c.toLowerCase().toUpperCase().toLowerCase());

/** The classes that Marked uses, for the characters in these texts. The model knows ASCII. */
export function tables(texts: string[]) {
  const points = [...new Set(texts.flatMap((text) => Array.from(text)))];
  const units = [...new Set(texts.flatMap((text) => text.split('')))];
  const all = (rule: RegExp) => points.filter((c) => rule.test(c)).map((c) => c.codePointAt(0));
  return {
    letter: all(/\p{L}/u),
    number: all(/\p{N}/u),
    mark: all(/\p{M}/u),
    format: all(/\p{Cf}/u),
    punctuation: all(/\p{P}/u),
    symbol: all(/\p{S}/u),
    fold: units.filter((c) => fold(c) !== c).map((c) => [c.charCodeAt(0), codes(fold(c))]),
  };
}
