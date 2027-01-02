// Compares a stream with the installed version of Marked, whichever it is. versions.ts runs it.
import assert from 'node:assert/strict';
import { createIncrementalLexer, createMarkdownExtension, type MarkdownOptions } from 'deltadown';
import { Lexer, Marked, marked } from 'marked';
import { markedFingerprint } from '../src/versions.ts';

const text = `# Title

Some **bold** text, \`code\` and
  an indented line with www.example.org。

- [x] one
- two *words*
  - three

    more

> A quote
> - with a list
lazy

| a | b |
| - | :-: |
| 1 | [x][ref] |
| \u3000 | c\\|d |

\`\`\`js
const a = 1;


\`\`\`

[ref]: /url "title"

<div>html</div>

中文**重点：**后面 ~one~ ~~two~~ https://example.org，然后 <ref id="1">x</ref> end
`;
const settings: (MarkdownOptions | undefined)[] = [
  undefined,
  { cjkEmphasis: true, singleTilde: false, cjkUrlBoundary: true },
  { tags: { ref: { attributes: ['id'] } } },
  { math: true, footnotes: true },
];

for (const options of settings) {
  const oracle = new Marked(options ? createMarkdownExtension(options) : {});
  for (const size of [1, 7, 60]) {
    const stream = createIncrementalLexer(options);
    const parser = new Marked(createIncrementalLexer(options).extension);
    const history: [unknown, string][] = [];
    for (let end = size; end < text.length + size; end += size) {
      const source = text.slice(0, end);
      const tokens = stream.write(text.slice(end - size, end));
      assert.deepStrictEqual(tokens, oracle.lexer(source), source);
      assert.deepStrictEqual(tokens, stream.end());
      assert.equal(parser.parse(source), oracle.parse(source), source);
      if (end % (size * 20) === 0) history.push([tokens, JSON.stringify(tokens)]);
    }
    for (const [tokens, json] of history) assert.equal(JSON.stringify(tokens), json);
    const edited = `${text.slice(0, 90)}, and *more*.\n\n${text.slice(120)}`;
    for (const source of [edited, text, ''])
      assert.deepStrictEqual(stream.update(source), oracle.lexer(source));
  }
}

// Finished blocks keep their identity, and an error loses no text.
const stream = createIncrementalLexer();
const [first] = stream.write('One\n\nTwo');
assert.strictEqual(stream.write(' more')[0], first);
const { lex, inlineTokens } = Lexer.prototype;
const fail = () => {
  throw new RangeError('stack');
};
Object.assign(Lexer.prototype, { lex: fail, inlineTokens: fail });
assert.throws(() => stream.write('\n\n> [x](y'), RangeError);
Object.assign(Lexer.prototype, { lex, inlineTokens });
assert.deepStrictEqual(stream.write(')'), marked.lexer('One\n\nTwo more\n\n> [x](y)'));

// The alternative text of an image has no HTML. That depends on how Marked calls an extension.
const syntax = { math: true, footnotes: true };
for (const { extension } of [
  { extension: createMarkdownExtension(syntax) },
  createIncrementalLexer(syntax),
]) {
  const html = new Marked(extension).parse('![A $$x$$[^1] b](/u)\n\n[^1]: Note', { async: false });
  assert.match(html, /<img src="\/u" alt="A x b">/);
}

console.log(stream.incremental ? 'incremental' : 'complete', markedFingerprint());
