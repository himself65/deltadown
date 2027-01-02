// Which spaces and line endings belong to a token, as Marked 18.4.5 reads them.
// Each case names the write that has to stay on a fast path and one that has to leave it.
import assert from 'node:assert/strict';
import { createIncrementalLexer } from 'deltadown';
import { marked } from 'marked';
import { describe, test } from 'vitest';
import { tokenAt } from './tokens.ts';

function replay(...chunks: string[]) {
  const stream = createIncrementalLexer();
  const history: [unknown, unknown][] = [];
  let source = '';
  function write(chunk: string) {
    source += chunk;
    const before = stream.stats;
    const tokens = stream.write(chunk);
    history.push([tokens, marked.lexer(source)]);
    for (const [actual, expected] of history) assert.deepStrictEqual(actual, expected, source);
    const { stats } = stream;
    return {
      tokens,
      blocks: stats.lexCalls - before.lexCalls,
      units: stats.lexUnits - before.lexUnits,
    };
  }
  for (const chunk of chunks) write(chunk);
  return write;
}

describe('an open fence', () => {
  test('keeps blank lines at the end of its text', () => {
    const write = replay('```js\n');
    const texts = ['a', '\n', '\n', '\n', 'b', '\n\n', 'c\n'].map((chunk) => {
      const { tokens, blocks } = write(chunk);
      assert.equal(blocks, 0, JSON.stringify(chunk));
      return tokenAt(tokens, 0, 'code').text;
    });
    assert.deepStrictEqual(texts, [
      'a',
      'a',
      'a\n\n',
      'a\n\n\n',
      'a\n\n\nb',
      'a\n\n\nb\n\n',
      'a\n\n\nb\n\nc',
    ]);
  });

  test('keeps a first line that is blank', () => {
    const write = replay('~~~\n', '\n');
    assert.equal(tokenAt(write('').tokens, 0, 'code').text, '\n');
    assert.equal(tokenAt(write('a').tokens, 0, 'code').text, '\na');
  });

  test('closes after a blank line, and opens again', () => {
    const write = replay('```\na\n\n');
    assert.equal(tokenAt(write('```').tokens, 0, 'code').text, 'a\n\n');
    assert.equal(tokenAt(write('x').tokens, 0, 'code').text, 'a\n\n```x');
  });
});

describe('a list', () => {
  test('keeps one space at its end', () => {
    const write = replay('- **a** b', ' c');
    const { tokens, blocks } = write(' ');
    assert.equal(blocks, 0);
    assert.equal(tokenAt(tokens, 0, 'list').raw, '- **a** b c ');
    assert.equal(write('d').blocks, 0);
  });

  test('gives a tab at its end back to Marked', () => {
    const write = replay('- **a** b', ' c');
    assert.ok(write('\t').blocks);
    write('d');
  });
});

describe('a paragraph', () => {
  test('drops the indentation of its lines from its text', () => {
    const write = replay('**One** two\n', '  three');
    const { tokens, blocks } = write(' four');
    const paragraph = tokenAt(tokens, 0, 'paragraph');
    assert.equal(blocks, 0);
    assert.equal(paragraph.raw, '**One** two\n  three four');
    assert.equal(paragraph.text, '**One** two\nthree four');
    assert.ok(write('\n  ---').blocks);
  });

  test('is not left by a heading before its line ends', () => {
    const write = replay('Text\n# Head');
    // An older version turns this back into text, so the paragraph is read again.
    assert.equal(write('\u2028more').units, 'Text\n# Head\u2028more'.length);
    const next = replay('Text\n# Head\n');
    assert.equal(next('more').units, '# Head\nmore'.length);
  });

  test('is not left by a table that cannot stand alone', () => {
    for (const header of ['    a|b', '\ta|b', '<b>a|b', '[a|b']) {
      const write = replay(`Text\n${header}\n-|-\n`);
      write('1|2');
      write('\n3|4');
    }
    const write = replay('Text\na|b\n-|-\n');
    assert.equal(write('1|2').units, 0);
  });

  test('has no address after a full stop of full width', () => {
    const write = replay('**One** 二。ww', 'w', '.example.org');
    write(' and www');
    write('.example.org');
  });
});

describe('a heading', () => {
  test('keeps the white space at its ends that is not a space or a tab', () => {
    for (const [source, text] of [
      ['# a\u3000', 'a\u3000'],
      ['# \u00a0a', '\u00a0a'],
      ['## ~~a~~\u3000 \t', '~~a~~\u3000'],
    ] as const) {
      const { tokens } = replay('Text\n\n')(source);
      assert.equal(tokenAt(tokens, 2, 'heading').text, text);
      const write = replay(source);
      write('b');
      write(' c\n\n# d\u3000');
    }
  });

  test('is still read without Marked if it has no such white space', () => {
    const write = replay('Text\n\n');
    assert.equal(write('# a *b* ').blocks, 0);
    const open = replay('# \t a');
    assert.equal(open(' b').blocks, 0);
  });
});

test('a cell keeps the white space that is not ASCII', () => {
  const write = replay('|a|b|\n|-|-|\n');
  const { tokens, blocks } = write('|\u3000| x\u00a0\t|');
  assert.equal(blocks, 0);
  assert.deepStrictEqual(
    tokenAt(tokens, 0, 'table').rows[0]?.map((cell) => cell.text),
    ['\u3000', 'x\u00a0'],
  );
  assert.ok(write('\n\nNext').tokens.length > 1);
});

test('an item in a quote reads its text like Marked', () => {
  const write = replay('> - a\n>   ', 'b', '\n>\n>   c');
  write('\n> - d');
  write('\nlazy');
});

test('a table in an item measures its tabs from the start of the line', () => {
  for (const chunks of [
    ['- z\n  - \t|', '-'],
    ['- >\t|', '-'],
    ['- -\n  -\t|', '-\n    -'],
    ['- z\n   * 0) \t-', '|'],
    // Any white space can stand before the delimiter row.
    ...['\f', '\u00a0', '\u2003'].flatMap((space) => [
      [`- a\n  ${space}|-|\n  -\tb`, '\n      c'],
      [`- a\n  >\t\n  ${space}-`, '|'],
    ]),
  ])
    replay(...chunks)('\n  x');
  const write = replay('- z\n  - a\tb', ' c');
  assert.equal(write(' d').units, 0);
  // A delimiter row has no digits behind its first colon or pipe.
  for (const line of ['12:30', '12|30', '12\u00a0: 30'])
    assert.equal(replay(`- a\tb\n  ${line}`, '\n  c')('\n  d').units, 0, line);
});

test('a task can have any white space of one line in its brackets', () => {
  for (const mark of ['\t', '\f', '\u00a0', '\u3000', '\u2028']) {
    replay('- [', mark, ']', ' ', 'a', ' b', '\n- c', ' d');
    replay(`1. [${mark}]\t`, 'a', '\n\n2. b');
    replay(`- a\n- [${mark}] b\n`, '\n- c');
  }
});

test('a label keeps the white space that Marked does not collapse', () => {
  const write = replay('[a\vb] [a b]\n\n', '[a b]: /space\n\n');
  const { tokens } = write('[a\vb]: /tab');
  assert.deepStrictEqual(Object.keys(tokens.links), ['a b', 'a\vb']);
});

test('neither a label nor a title crosses a blank line', () => {
  const write = replay('[ref]\n\n[a\n\n', 'b]: /u', '\n\n[ref]: /v "one\n\n');
  const { tokens } = write('two"');
  assert.deepStrictEqual(Object.keys(tokens.links), []);
  assert.equal(write('\n\n[ref]: /w').tokens.links.ref?.href, '/w');
});
