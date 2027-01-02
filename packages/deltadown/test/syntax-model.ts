import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension, type MarkdownOptions } from 'deltadown';
import { Marked, type Token } from 'marked';

// Random documents out of the pieces that matter here, in random writes. After every write the
// tokens have to be the ones that a new stream reads from the text so far. Nothing in them, in the
// links or in the HTML may stand for a formula or a note.

const pieces = [
  '$$',
  '$$',
  '\\[',
  '\\]',
  '\\(',
  '\\)',
  '$',
  '$x$',
  '$$a$$',
  '\\[b\\]',
  '\\(c|d\\)',
  '$5',
  '\\$',
  '\\\\',
  '\\',
  '[^1]',
  '[^b]',
  '[^1]: ',
  '[^b]:',
  '\n[^1]: Note',
  '[^',
  ']',
  '[a](u)',
  '[a]: /u',
  '[a]: https://b.c/\\(',
  '[a]: /u$$x$$ "the \\(t\\)"\n\n',
  '[\\(a\\)]: /u',
  '[a]',
  '![a]',
  '](/u\\(x\\)) ',
  ' "',
  '\n',
  '\n',
  '\n\n',
  '\n\n',
  '\r\n',
  '\r',
  '\n- ',
  '\n1. ',
  '\n  ',
  '\n   ',
  '\n    ',
  '\n> ',
  '\n>',
  '\n> > ',
  '\n>> \n',
  '- ',
  '\t',
  '`',
  '``',
  '```',
  '\n```\n',
  '\n~~~\n',
  '**',
  '*',
  '_',
  '~~',
  '# ',
  '\n# ',
  '\n---\n',
  '=',
  '\n===\n',
  '| a | b |\n|---|---|\n| ',
  ' | ',
  '\n| ',
  '<stock>',
  '</stock>',
  '<b>',
  '<',
  '<!--',
  '-->',
  'https://a.b/c',
  'word',
  'x',
  ' ',
  ' ',
  '中文',
  '，',
  '\ue0001\ue001',
  '\ue002',
  '&amp;',
  '!',
  '😀',
];
const settings: MarkdownOptions[] = [
  { math: { singleDollar: true }, footnotes: true },
  { math: true },
  { footnotes: true },
  {
    math: { singleDollar: true },
    footnotes: true,
    tags: { stock: {} },
    singleTilde: false,
    cjkEmphasis: true,
    cjkUrlBoundary: true,
  },
];

function random(seed: number) {
  let state = seed;
  return (limit: number) => {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    return Math.floor((state / 2 ** 32) * limit);
  };
}

/** Fails if a placeholder is in the output. In HTML it can be in an address. */
function checkText(source: string, output: unknown): void {
  // The document can have these characters itself.
  if (/[\ue000-\ue003]/.test(source)) return;
  // JSON leaves out the links, as they are a property of an array.
  const text = JSON.stringify(output, (_, value: unknown) =>
    Array.isArray(value) ? Object.assign({}, value) : value,
  );
  assert.doesNotMatch(text, /[\ue000-\ue003]|%EE%80%8[0-3]/i, JSON.stringify(source));
}

export function checkSyntax(seed: number, documents: number): number {
  const next = random(seed);
  let checks = 0;
  for (let n = 0; n < documents; n++) {
    const options = settings[n % settings.length] ?? {};
    const doc = Array.from({ length: 2 + next(22) }, () => pieces[next(pieces.length)]).join('');
    const fresh = (source: string) => {
      const tokens = createIncrementalLexer(options).write(source);
      checkText(source, tokens);
      return tokens;
    };
    const stream = createIncrementalLexer(options);
    const edited = createIncrementalLexer(options);
    const renderer = new Marked(createIncrementalLexer(options).extension);
    const history: [Token[], Token[]][] = [];
    const most = 1 + next(8);
    for (let at = 0; at < doc.length; ) {
      const size = 1 + next(most);
      const tokens = stream.write(doc.slice(at, at + size));
      at = Math.min(doc.length, at + size);
      const prefix = doc.slice(0, at);
      const message = JSON.stringify({ seed, n, prefix, options });
      const expected = fresh(prefix);
      assert.deepStrictEqual(tokens, expected, message);
      // The same text with its end taken back, or with a change in the middle.
      const other =
        prefix.slice(0, next(at + 1)) + String(next(3) ? '' : pieces[next(pieces.length)]);
      assert.deepStrictEqual(
        edited.update(other),
        fresh(other),
        `${message} edit ${JSON.stringify(other)}`,
      );
      if (!next(4)) {
        const html = new Marked(createMarkdownExtension(options)).parse(prefix);
        checkText(prefix, html);
        assert.equal(renderer.parse(prefix), html, message);
      }
      history.push([tokens, expected]);
      checks += 2;
    }
    for (const [tokens, before] of history) assert.deepStrictEqual(tokens, before);
  }
  return checks;
}

if (import.meta.main) {
  const [seed = 1, documents = 20000] = process.argv.slice(2).map(Number);
  console.log({ seed, documents, checks: checkSyntax(seed, documents) });
}
