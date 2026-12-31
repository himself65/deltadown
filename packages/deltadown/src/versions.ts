import { Lexer } from 'marked';

// Marked does not export its version, but almost every version changes a rule. These are the
// fingerprints of the versions that the fast paths have been checked with. test/versions.ts prints
// that of a new version, and tests also those that change only code.
const verified = new Map([
  ['1ofuskp', ['18.4.3', '18.4.4']],
  ['gw7pd8', ['18.4.5']],
]);

// Engines differ in how they write a slash or a line feed in the source of a rule.
function canonical({ source, flags }: RegExp): string {
  const text = source.replace(/\\[^]/g, (pair) => (pair === '\\/' ? '/' : pair));
  return `${text.replaceAll('\n', '\\n')}/${flags}`;
}

/** A hash of every rule of the installed Marked. */
function fingerprint(): string {
  let hash = 0x811c9dc5;
  function add(name: string, value: unknown): void {
    if (value instanceof RegExp) {
      const text = `${name} ${canonical(value)}\n`;
      for (let i = 0; i < text.length; i++) hash = Math.imul(hash ^ text.charCodeAt(i), 0x01000193);
    } else if (typeof value === 'function') {
      // The rules of list items depend on the indentation.
      add(name, (value as (indent: number) => unknown)(3));
    } else if (typeof value === 'object' && value !== null) {
      const rules = value as Record<string, unknown>;
      for (const key of Object.keys(rules).sort()) add(`${name}.${key}`, rules[key]);
    }
  }
  add('', Lexer.rules);
  return (hash >>> 0).toString(36);
}

let known: string | undefined;

/** The fingerprint of the installed Marked. Computed once, when first needed. */
export function markedFingerprint(): string {
  known ??= fingerprint();
  return known;
}

/** The versions of Marked that the fast paths know. */
export function verifiedVersions(): string[] {
  return [...verified.values()].flat();
}

/** Whether the fast paths read text like the installed Marked. */
export function supportsMarked(): boolean {
  return verified.has(markedFingerprint());
}
