// One page per library with the production build of React, one script for all engines, and the size
// of each library alone: what a page needs at once, and what the library loads later by itself.
import { mkdirSync, writeFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import { build } from 'vite';

export const libraries = {
  deltadown: '@deltadown/react',
  'deltadown-styled': '@deltadown/react/ui',
  streamdown: 'Streamdown',
  'streamdown-plain': 'Streamdown, plain',
  'react-markdown': 'react-markdown',
  'markdown-to-jsx': 'markdown-to-jsx',
};

/** The same with colors in code, for `colors.mjs`. */
export const highlighters = {
  'deltadown-code': '@deltadown/react/code',
  'streamdown-code': '@streamdown/code',
};

const root = import.meta.dirname;

async function bundle(entry, options = {}) {
  const { output } = (
    await build({
      root,
      configFile: false,
      logLevel: 'error',
      // Local packages are links to folders with a React of their own. Use one for all.
      resolve: { dedupe: ['react', 'react-dom', 'marked', 'deltadown'], ...options.resolve },
      define: { 'process.env.NODE_ENV': '"production"' },
      build: {
        write: false,
        minify: true,
        target: options.target,
        lib: { entry, formats: [options.format ?? 'iife'], name: 'bench' },
        rolldownOptions: { external: options.external, output: { codeSplitting: false } },
      },
    })
  )[0];
  return output.map((part) => part.code ?? '').join('');
}

/** What an application imports to parse GitHub Flavored Markdown. */
const parsers = {
  deltadown: "export { createIncrementalLexer } from 'deltadown'",
  marked: "export { Lexer } from 'marked'",
  'markdown-it': "export { default } from 'markdown-it'",
  remark: `export { fromMarkdown } from 'mdast-util-from-markdown'
export { gfm } from 'micromark-extension-gfm'
export { gfmFromMarkdown } from 'mdast-util-gfm'`,
  'stream-markdown-parser':
    "export { getMarkdown, parseMarkdownToStructure } from 'stream-markdown-parser'",
  '@incremark/core': "export { createIncremarkParser } from '@incremark/core'",
  '@lezer/markdown': `export { GFM, parser } from '@lezer/markdown'
export { TreeFragment } from '@lezer/common'`,
  'streaming-markdown': "export { parser, parser_write, parser_end } from 'streaming-markdown'",
};

async function size(entry) {
  const { output } = await build({
    root,
    configFile: false,
    logLevel: 'error',
    resolve: { dedupe: ['react', 'react-dom', 'marked', 'deltadown'] },
    define: { 'process.env.NODE_ENV': '"production"' },
    build: {
      write: false,
      minify: true,
      modulePreload: false,
      rolldownOptions: {
        input: entry,
        // Like a page that uses all of it.
        preserveEntrySignatures: 'allow-extension',
        external: [/^react($|\/)/, /^react-dom($|\/)/],
      },
    },
  });
  const parts = new Map(output.filter((part) => part.code).map((part) => [part.fileName, part]));
  const first = new Set();
  const visit = (name) => {
    if (!parts.has(name) || first.has(name)) return;
    first.add(name);
    parts.get(name).imports.forEach(visit);
  };
  for (const part of parts.values()) if (part.isEntry) visit(part.fileName);
  const sum = (names) => {
    const codes = names.map((name) => parts.get(name).code);
    return {
      minified: codes.reduce((total, code) => total + Buffer.byteLength(code), 0),
      gzip: codes.reduce((total, code) => total + gzipSync(code, { level: 9 }).length, 0),
    };
  };
  const later = [...parts.keys()].filter((name) => !first.has(name));
  return { ...sum([...first]), ...(later.length && { later: sum(later) }) };
}

if (import.meta.main) {
  mkdirSync(`${root}/dist`, { recursive: true });
  const sizes = { react: {}, parsers: {} };
  for (const name of Object.keys({ ...libraries, ...highlighters })) {
    const message = `${root}/src/${name}.jsx`;
    const page = await bundle(`${root}/src/page.jsx`, { resolve: { alias: { message } } });
    writeFileSync(`${root}/dist/${name}.js`, page);
    if (libraries[name]) sizes.react[name] = await size(message);
  }
  writeFileSync(`${root}/dist/engine.js`, await bundle(`${root}/src/engine.js`, { target: 'es2020' }));
  for (const [name, code] of Object.entries(parsers)) {
    const entry = `${root}/dist/${name.replace(/\W/g, '-')}-parser.js`;
    writeFileSync(entry, code);
    sizes.parsers[name] = await size(entry);
  }
  writeFileSync(`${root}/results/sizes.json`, `${JSON.stringify(sizes, null, 2)}\n`);
  console.table({ ...sizes.react, ...sizes.parsers });
}
