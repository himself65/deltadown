// How long one write takes in parsers, without drawing anything, in Node. Each parser has its own
// process, warmed up with a second of answers. Only the writes at the end of a text are measured:
// the last of 1, 5 and 20 answers, and the last 20 rows of a table. Each write counts with the
// median of at least 5 rounds.
//
//   node parsers.mjs [characters per write]
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { cpus } from 'node:os';
import { answer, texts } from './texts.mjs';

// `load` returns a function that starts a stream. A stream takes the new text and all text so far.
// The incremental ones have `same`: what must be equal to the result for all text at once.
export const parsers = {
  deltadown: {
    output: 'Marked tokens',
    async load() {
      const { createIncrementalLexer } = await import('deltadown');
      return () => {
        const stream = createIncrementalLexer();
        return (chunk) => stream.write(chunk);
      };
    },
    same: (tokens) => JSON.stringify([tokens, tokens.links]),
  },
  marked: {
    output: 'Marked tokens',
    async load() {
      const { Lexer } = await import('marked');
      return () => (_, text) => Lexer.lex(text);
    },
  },
  'markdown-it': {
    output: 'tokens',
    async load() {
      const { default: MarkdownIt } = await import('markdown-it');
      const parser = new MarkdownIt({ linkify: true });
      return () => (_, text) => parser.parse(text, {});
    },
  },
  remark: {
    output: 'mdast',
    async load() {
      const { fromMarkdown } = await import('mdast-util-from-markdown');
      const { gfm } = await import('micromark-extension-gfm');
      const { gfmFromMarkdown } = await import('mdast-util-gfm');
      const options = { extensions: [gfm()], mdastExtensions: [gfmFromMarkdown()] };
      return () => (_, text) => fromMarkdown(text, options);
    },
  },
  satteri: {
    output: 'HTML, from native code',
    async load() {
      const { markdownToHtml } = await import('satteri');
      return () => (_, text) => markdownToHtml(text).html;
    },
  },
  'stream-markdown-parser': {
    output: 'nodes',
    async load() {
      const { getMarkdown, parseMarkdownToStructure } = await import('stream-markdown-parser');
      return () => {
        // It takes all text and keeps the finished blocks of the last one here.
        const parser = getMarkdown();
        return (_, text) => parseMarkdownToStructure(text, parser, { final: false });
      };
    },
    same: (nodes) => JSON.stringify(nodes),
  },
  '@incremark/core': {
    output: 'mdast',
    async load() {
      const { createIncremarkParser } = await import('@incremark/core');
      return () => {
        const parser = createIncremarkParser({ gfm: true });
        return (chunk) => {
          parser.append(chunk);
          return parser.getAst();
        };
      };
    },
    same: (tree) =>
      JSON.stringify(tree, (key, value) => (key === 'position' || key === 'id' ? undefined : value)),
  },
  '@lezer/markdown': {
    output: 'positions in the text',
    async load() {
      const { GFM, parser: base } = await import('@lezer/markdown');
      const { TreeFragment } = await import('@lezer/common');
      const parser = base.configure(GFM);
      return () => {
        let tree;
        return (chunk, text) => {
          const at = text.length - chunk.length;
          const kept = tree && TreeFragment.addTree(tree);
          const change = [{ fromA: at, toA: at, fromB: at, toB: text.length }];
          tree = parser.parse(text, kept && TreeFragment.applyChanges(kept, change));
          return tree;
        };
      };
    },
    same(tree) {
      const nodes = [];
      tree.iterate({ enter: ({ name, from, to }) => void nodes.push(name, from, to) });
      return nodes.join(' ');
    },
  },
  'streaming-markdown': {
    output: 'calls to a renderer',
    async load() {
      const smd = await import('streaming-markdown');
      return () => {
        const calls = [];
        const add = (...call) => {
          const last = calls.at(-1);
          if (call[0] === 'text' && last?.[0] === 'text') last[1] += call[1];
          else calls.push(call);
        };
        const parser = smd.parser({
          data: null,
          add_token: (_, type) => add('open', type),
          end_token: () => add('close'),
          add_text: (_, text) => add('text', text),
          set_attr: (_, type, value) => add('set', type, value),
        });
        return (chunk) => {
          smd.parser_write(parser, chunk);
          return calls;
        };
      };
    },
    same: (calls) => JSON.stringify(calls),
  },
};

const step = Number(process.argv[2] ?? 24);
const { text: table } = texts.table;
const cases = {
  ...Object.fromEntries([1, 5, 20].map((n) => [answer.length * n, [answer.repeat(n), answer.length * (n - 1)]])),
  table: [table, table.indexOf('\n| 81 |')],
};
const quantile = (values, q) => {
  const sorted = values.toSorted((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * q))];
};

async function measure({ load, same }) {
  const start = await load();
  const begin = performance.now();
  while (performance.now() - begin < 1000) {
    const write = start();
    for (let end = step; end < answer.length + step; end += step)
      write(answer.slice(end - step, end), answer.slice(0, end));
  }
  const times = {};
  for (const [name, [text, from]] of Object.entries(cases)) {
    const runs = [];
    const begin = performance.now();
    while (runs.length < 5 || (runs.length < 50 && performance.now() - begin < 1000)) {
      const write = start();
      // A parser that starts over does not need the earlier writes.
      let end = from % step;
      if (!same) end = from;
      else write(text.slice(0, end), text.slice(0, end));
      for (; end < from; end += step) write(text.slice(end, end + step), text.slice(0, end + step));
      const run = [];
      for (; end < text.length; end += step) {
        const chunk = text.slice(end, end + step);
        const all = text.slice(0, end + step);
        const before = performance.now();
        write(chunk, all);
        run.push(performance.now() - before);
      }
      runs.push(run);
    }
    const medians = runs[0].map((_, i) => quantile(runs.map((run) => run[i]), 0.5));
    times[name] = { p50: quantile(medians, 0.5), p95: quantile(medians, 0.95) };
  }
  if (!same) return { times };
  // Is the result of each write what the same parser returns for all text at once?
  const write = start();
  let different = 0;
  let writes = 0;
  for (let end = step; end < answer.length + step; end += step) {
    writes++;
    const all = answer.slice(0, end);
    if (same(write(answer.slice(end - step, end), all)) !== same(start()(all, all))) different++;
  }
  return { times, different, writes };
}

if (import.meta.main && process.env.PARSER) {
  console.log(JSON.stringify(await measure(parsers[process.env.PARSER])));
} else if (import.meta.main) {
  const results = {};
  for (const [name, { output }] of Object.entries(parsers)) {
    const args = [import.meta.filename, String(step)];
    const env = { ...process.env, PARSER: name };
    results[name] = { output, ...JSON.parse(execFileSync(process.execPath, args, { env })) };
    const { times, different, writes } = results[name];
    const shown = Object.values(times).map(({ p50, p95 }) => `${p50.toFixed(4)} / ${p95.toFixed(4)}`);
    console.log(name.padEnd(24), ...shown.map((text) => text.padEnd(20)), writes ? `${different} of ${writes} differ` : '');
  }
  const { dependencies } = createRequire(import.meta.url)('./package.json');
  const about = {
    date: new Date().toISOString().slice(0, 10),
    machine: cpus()[0].model,
    node: process.version,
    versions: dependencies,
    step,
    cases: Object.keys(cases),
    sizes: JSON.parse(readFileSync(`${import.meta.dirname}/results/sizes.json`, 'utf8')).parsers,
  };
  writeFileSync(`${import.meta.dirname}/results/parsers.json`, `${JSON.stringify({ about, results }, null, 2)}\n`);
}
