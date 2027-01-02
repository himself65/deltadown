import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readdirSync, readFileSync } from 'node:fs';
import { createIncrementalLexer } from 'deltadown';
import { Lexer, marked, type Token } from 'marked';
import { tokenAt } from './tokens.ts';

interface Law {
  law: 'code' | 'html' | 'paragraph' | 'heading';
  first: string;
  bodies: [body: string, isOpen: boolean][];
}

interface Example {
  first: string;
  steps: { chunk: string; raw: string | null; text: string | null }[];
}

const vectors = execFileSync(
  'lake',
  ['env', 'lean', '-DwarningAsError=true', '--run', 'WholeVectors.lean'],
  {
    cwd: new URL('../proofs/', import.meta.url),
    encoding: 'utf8',
    maxBuffer: 32 * 1024 * 1024,
  },
);

// A list keeps an indented block to itself, so there the laws only cover unindented ones.
const list = '- a\n\n';
const intros = ['', '# A\n\n', list];
const covers = (before: string, source: string) => before !== list || !source.startsWith(' ');
const normalize = (text: string) => text.replace(/\r\n?/g, '\n');

function textOf(token: Token | undefined): unknown {
  return token && 'text' in token ? token.text : undefined;
}

let inputs = 0;
let openInputs = 0;
let entered = 0;
/** The law holds for every dictionary, also for one from the text before the cut. */
function withDictionary(source: string) {
  const lexer = new Lexer();
  Object.assign(lexer.tokens.links, { a: { href: '/a', title: undefined }, x: { href: '/x' } });
  return lexer.lex(source);
}
// The laws of Grammar, on complete inputs and against Marked alone.
function checkLaw({ law, first, bodies }: Law) {
  for (const before of intros) {
    const settled = before ? marked.lexer(before) : [];
    for (const [body, isOpen] of bodies) {
      const source = first + body;
      if (!covers(before, source)) continue;
      const tokens = marked.lexer(before + source);
      const last = tokens[settled.length];
      // The visible text of an open fence: one final line feed is hidden after a filled line.
      const code = body.replace(/(?<=[^\n])\n$/, '');
      const texts = {
        code,
        html: source,
        paragraph: source,
        heading: source.replace(/^#+[ \t]+/, '').replace(/ +$/, ''),
      };
      const text = texts[law];
      const whole =
        tokens.length === settled.length + 1 &&
        last?.type === law &&
        last.raw === source &&
        textOf(last) === text;
      if (isOpen) {
        assert.ok(whole, JSON.stringify(before + source));
        assert.deepStrictEqual(tokens.slice(0, settled.length), [...settled]);
        assert.equal(Object.keys(tokens.links).length, 0);
        if (!before) assert.deepStrictEqual([...withDictionary(source)], [...tokens]);
        if (law === 'heading') {
          const heading = tokenAt(tokens, settled.length, 'heading');
          assert.equal(heading.depth, /^#+/.exec(source)?.[0].length);
          assert.deepStrictEqual(heading.tokens, [
            { type: 'text', raw: text, text, escaped: false },
          ]);
        }
        if (law === 'paragraph')
          assert.deepStrictEqual(tokenAt(tokens, settled.length, 'paragraph').tokens, [
            { type: 'text', raw: source, text: source, escaped: false },
          ]);
        openInputs++;
      } else if (law === 'code') {
        // For fences the model is exact: a closing line always changes the token.
        assert.ok(!whole, JSON.stringify(before + source));
      }
      // The other way round: an open block of the runtime has to meet the premises of a law.
      const stream = createIncrementalLexer();
      stream.write(before + source);
      const { literals } = stream.stats;
      stream.write('z');
      if (last?.type === law && stream.stats.literals > literals && whole) {
        assert.ok(isOpen, JSON.stringify(before + source));
        entered++;
      }
      inputs++;
    }
  }
}

let prefixes = 0;
let declined = 0;
let indented = 0;
function replay({ first, steps }: Example) {
  for (const before of intros) {
    if (!covers(before, first)) continue;
    const stream = createIncrementalLexer();
    let source = before + first;
    stream.write(source);
    const index = before ? marked.lexer(before).length : 0;
    for (const { chunk, raw, text } of steps) {
      const { lexCalls } = stream.stats;
      source += chunk;
      const actual = stream.write(chunk);
      assert.deepStrictEqual(actual, marked.lexer(source), JSON.stringify(source));
      prefixes++;
      if (raw === null) {
        declined++;
        // A block that should have ended looks the same until more text follows.
        // After `www.` that has to be a letter.
        const letter = /^[ <`~]/.test(first) ? [] : ['a'];
        for (const more of [...letter, '\n', 'after', '\n\nend']) {
          source += more;
          assert.deepStrictEqual(stream.write(more), marked.lexer(source), JSON.stringify(source));
          prefixes++;
        }
        continue;
      }
      // The runtime may decline more often. It makes no cut before an indented block.
      if (before && first.startsWith(' ')) indented += Number(stream.stats.lexCalls > lexCalls);
      else assert.equal(stream.stats.lexCalls, lexCalls, JSON.stringify(source));
      assert.equal(actual.length, index + 1);
      assert.equal(actual[index]?.raw, raw);
      assert.equal(textOf(actual[index]), text);
      assert.equal(raw, normalize(source).slice(before.length));
    }
  }
}

const rows = vectors.trim().split('\n');
for (const line of rows) {
  const row = JSON.parse(line) as Law | Example;
  if ('law' in row) checkLaw(row);
  else replay(row);
}

// Lean strings cannot hold half a surrogate pair. The model declines such a write.
{
  const stream = createIncrementalLexer();
  let source = '';
  for (const chunk of ['a ', '\ud835', '\udcb3', ' b']) {
    source += chunk;
    assert.deepStrictEqual(stream.write(chunk), marked.lexer(source));
  }
}

// Every kind of open block has a row in the list of paths, so a new one cannot be forgotten.
const src = new URL('../src/', import.meta.url);
const readme = readFileSync(new URL('../proofs/README.md', import.meta.url), 'utf8');
const paths = /## Paths in the whole-stream theorem\n([\s\S]*?)\n## /.exec(readme)?.[1];
assert.ok(paths);
const kinds = new Set(
  readdirSync(src)
    .filter((name) => name.endsWith('.ts'))
    .flatMap((name) => [
      ...readFileSync(new URL(name, src), 'utf8').matchAll(/\bkind: '([\w-]+)';/g),
    ])
    .map((match) => match[1]),
);
assert.ok(kinds.has('fence') && kinds.has('html') && kinds.has('table'));
for (const kind of kinds)
  assert.ok(paths.includes(`\`${String(kind)}\``), `${String(kind)} is not listed`);

assert.deepStrictEqual(
  [rows.length, inputs, openInputs, entered, prefixes, declined, indented],
  [78159, 665921, 244939, 224516, 1146736, 138665, 13519],
);
console.log(
  'Lean / bundled JS / Marked agree on 1146736 prefixes of open fences, HTML blocks, lines of text and headings in the whole stream, ' +
    'and Marked follows the grammar laws on 665921 inputs.',
);
