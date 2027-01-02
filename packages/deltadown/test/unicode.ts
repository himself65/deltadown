// The classes of Unicode in the JavaScript engine, for the Lean model of Marked.

const codes = (text: string) => text.split('').map((unit) => unit.charCodeAt(0));

const small = (text: string) => text.toLowerCase();
const capital = (text: string) => text.toUpperCase();

/** The classes that Marked uses, for the characters in these texts. The model knows ASCII. */
export function tables(texts: string[]) {
  // Marked changes the case of a label three times, and each time there can be new characters. The
  // small sigma at the end of a word is one that no character becomes alone.
  const points = new Set(['ς', ...texts.flatMap((text) => Array.from(text))]);
  for (const change of [small, capital, small])
    for (const c of Array.from(points)) for (const next of change(c)) points.add(next);
  const all = Array.from(points);
  const some = (rule: RegExp) => all.filter((c) => rule.test(c)).map((c) => c.codePointAt(0));
  const changed = (change: (c: string) => string) =>
    all.filter((c) => change(c) !== c).map((c) => [c.codePointAt(0), codes(change(c))]);
  return {
    letter: some(/\p{L}/u),
    number: some(/\p{N}/u),
    mark: some(/\p{M}/u),
    format: some(/\p{Cf}/u),
    punctuation: some(/\p{P}/u),
    symbol: some(/\p{S}/u),
    small: changed(small),
    capital: changed(capital),
    cased: some(/\p{Cased}/u),
    ignorable: some(/\p{Case_Ignorable}/u),
  };
}
