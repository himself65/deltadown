// Smoke checks for the comparison adapters. Uses only synthetic inputs.
import assert from 'node:assert/strict';
import { marked } from 'marked';
import * as streamdown from './streamdown.mjs';
import * as qwen from './qwen.mjs';
import * as upstreamSplit from './.streamdown-qwen/streamdown.mjs';
import * as upstreamCli from './.streamdown-qwen/qwen.mjs';

const inputs = [
  'Title\n====\n\n*one*\n\n**two**\n\n### Three\n',
  'A\r\n\r\nB\r\n\r\n# C',
  'a\n#x',
  'A [reference][x]\n\n[x]: /target',
  '[^id]\n\n[^id]: A note',
  '| name | value |\n| :--- | ---: |\n| Ω | a |\n| 2 | **b** |\n',
  'a\n\n<div>\n\nx\n\n</div>\n\nother',
  '~~two~~ ~one~',
];
for (const text of inputs) {
  const prefixes = Array.from({ length: text.length }, (_, i) => text.slice(0, i + 1));
  const split = streamdown.create();
  const blocks = text.split('').map((chunk) => split.write(chunk));
  upstreamSplit.resetBenchmarkCache();
  assert.deepEqual(blocks, prefixes.map(upstreamSplit.parseMarkdownIntoBlocks));

  const cli = qwen.create();
  const projected = text.split('').map((chunk) => cli.write(chunk));
  const state = upstreamCli.createStreamingMarkdownLexerState();
  upstreamCli.clearMarkdownTokenCache();
  assert.deepEqual(
    projected,
    prefixes.map((prefix) => upstreamCli.lexStreamingMarkdown(prefix, state)),
  );

  const converted = streamdown.createWithMarked();
  for (const prefix of prefixes)
    assert.deepEqual(converted.write(prefix.at(-1)), marked.lexer(prefix));
}

const cli = qwen.create();
assert.equal(Object.hasOwn(cli.write('A'), 'links'), false);
assert.equal(cli.write('\n')[0].text, 'A\n');
assert.equal(marked.lexer('A\n')[0].text, 'A');
assert.equal(
  marked.lexer('~one~')[0].tokens[0].type,
  'del',
  'Qwen must leave stock Marked untouched',
);
const stock = qwen.createStock();
assert.equal(Object.hasOwn(stock.write('A'), 'links'), false);
assert.equal(stock.write('\n\n[x]: /ref').links.x.href, '/ref');
for (const make of [
  qwen.create,
  qwen.createStock,
  streamdown.create,
  streamdown.createWithMarked,
]) {
  const stream = make();
  stream.write('prior\n\nstream');
  stream.reset();
  assert.deepEqual(stream.write('next'), make().write('next'));
}
console.log(
  'Streamdown and Qwen adapters checked against pinned functions on',
  inputs.reduce((n, text) => n + text.length, 0),
  'prefixes.',
);
