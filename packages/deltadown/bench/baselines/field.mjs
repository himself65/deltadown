// Pinned, benchmark-only sources and MIT notices. See field.md for the engine changes.
import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { marked } from 'marked';

const cache = new URL('./.field/', import.meta.url);
export const revisions = {
  svelte: 'humanspeak/svelte-markdown/87635bfc673f561a4f3a75ad09318d75bf28f63b',
  opentui: 'anomalyco/opentui/d3da531732cfafbcfe4a2545724f1186aef4aeb3',
  lovia: 'cymoo/lovia/63a25b343cf88551126e36224100d3207dd269c8',
};

async function verify(name, path, digest) {
  const file = new URL(name + '/' + path.split('/').at(-1), cache);
  const bytes = await readFile(file).catch((error) => {
    if (error.code !== 'ENOENT') throw error;
  });
  const valid = (data) => createHash('sha256').update(data).digest('hex') === digest;
  if (bytes && valid(bytes)) return file;
  const url = `https://raw.githubusercontent.com/${revisions[name]}/${path}`;
  const response = await fetch(url, { signal: AbortSignal.timeout(30_000) });
  if (!response.ok) throw new Error(`HTTP ${response.status} at ${url}`);
  const downloaded = new Uint8Array(await response.arrayBuffer());
  if (!valid(downloaded)) throw new Error(`Source digest mismatch at ${url}`);
  await writeFile(file, downloaded);
  return file;
}

for (const name of Object.keys(revisions)) {
  await mkdir(new URL(name + '/', cache), { recursive: true });
}
const [opentui, lovia] = await Promise.all([
  verify('opentui', 'packages/core/src/renderables/markdown-parser.ts',
    '35cad287744ca63fa7b5501fd0bda3ae4d600b7107e83c6b4e07bdd49496c8fa'),
  verify('lovia', 'lovia/web/static/js/chat/stream-blocks.js',
    '126c27e9daa6f9ea1c499249c534cacd679363e0bd87253a30d72d6ab702aab8'),
  verify('opentui', 'LICENSE', 'd9c397a5dc5ac77a2a08fc967ea06a65317a4b5b8de48f6f732ffcb21737e3d2'),
  verify('lovia', 'LICENSE', 'aeffddae86b4b6061262ee1a3914697b3c7b4d2460f8a3543e1c99fff8f9c8e8'),
]);

// Stock Marked 18 has no heading slugger. Preserve the original beside the adapted ES module.
const runnable = new URL('lovia/adapter.mjs', cache);
const source = await readFile(lovia, 'utf8');
await writeFile(runnable, "import { marked } from 'marked';\n" +
  source.replace('tailParser.slugger.seen = { ...this.parser.slugger.seen };', ''));
const { BlockStream } = await import(runnable);
const { parseMarkdownIncremental } = await import(opentui);

export function openTuiTokens() {
  let state = null;
  return {
    update(source) {
      state = parseMarkdownIncremental(source, state, 2);
      return state.tokens;
    },
    get stableLinks() {
      return state.links;
    },
  };
}

export function loviaHtml() {
  const stream = new BlockStream();
  let prefix = '';
  const fallbacks = { linkdef: 0, html: 0, mismatch: 0 };
  return {
    fallbacks,
    update(source) {
      const result = stream.flush(source);
      if (result.fallback) {
        fallbacks[result.fallback]++;
        prefix = '';
        return marked.parse(source);
      }
      prefix += result.committed.join('');
      return prefix + result.tail;
    },
  };
}

// Reuse the pinned parser unchanged. Attach the stock lexer to its lexAndClean
// import to measure tail-window selection and token reuse without Svelte cleanup.
const svelte = new URL('svelte/', cache);
const files = {
  LICENSE: 'd8257228c37bd4577e7d3f322b61de1be361d17b057b3dc5ce53cf7606c26b09',
  'incremental-parser.ts': 'bae61f6b59d8b2dc52fb8c85913c0b9c5b64181b31d0fbe117227ab4db1d3a77',
  'streaming-token-reuse.ts': '1eaab2e58a263ea0acbb7252016461a6d96c88ab892f30f236507955cb920b78',
  'tail-window.ts': 'c75ae46cf210da08dd62d858bfbc59edec22943c7a85069f43d02b20dadad47f',
  'void-elements.ts': 'b98fa1b616fdad69e5791a860cafe1d1a052be21bdb7fa5cedc9352472138e77',
  'token-cleanup.ts': '4b97329b75654bbeea914247f6774cad77e2c0067b381ec2ef322d5e01e20d97',
};
await Promise.all(Object.entries(files).map(([name, hash]) =>
  verify('svelte', name === 'LICENSE' ? name : 'src/lib/utils/' + name, hash)));
await writeFile(new URL('package.json', svelte), JSON.stringify({ type: 'module', imports: {
  '#lib/utils/parse-and-cache.js': './stock.mjs',
  '#lib/utils/token-cleanup.js': './guards.ts',
  '#lib/utils/*.js': './*.ts',
}}));
await writeFile(new URL('stock.mjs', svelte), `
import { Lexer } from 'marked';
export function lexAndClean(source, options, inline, links) {
  if (inline) throw new Error('Expected a block update');
  const lexer = new Lexer({ ...options });
  if (links) Object.assign(lexer.tokens.links, links);
  return lexer.lex(source);
}
`);

// These SHA-verified source ranges contain exactly the three HTML boundary
// predicates and their constants. The omitted component code uses htmlparser2.
const lines = (await readFile(new URL('token-cleanup.ts', svelte), 'utf8')).split('\n');
await writeFile(new URL('guards.ts', svelte),
  [...lines.slice(25, 58), ...lines.slice(469, 537)].join('\n'));
const { IncrementalParser } = await import(new URL('incremental-parser.ts', svelte));

export function svelteTokens() {
  const parser = new IncrementalParser({ gfm: true });
  let result;
  return {
    update(source) {
      result = parser.update(source);
      return result.tokens;
    },
    get usedTailWindow() {
      return result.usedTailWindow;
    },
  };
}
