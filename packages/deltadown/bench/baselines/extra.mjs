// Benchmark-only sources. The upstream notices stay beside the originals in .extra/.
import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { marked } from 'marked';

const cache = new URL('./.extra/', import.meta.url);
export const revisions = {
  duya: 'lava-chen/duya/5d456ba1f5983f5a1bd78ce616c1d1b574785d93',
  keryx: 'MrCipherSmith/keryx/0b7db36d94a4a5556d46997110c22a5f6c87f9b3',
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
const [duya, keryx] = await Promise.all([
  verify('duya', 'apps/cli/src/tui/extensions/builtin/markdown/lexer.ts',
    '50cff314319cc63b587ce16df85d3e8c2d7d0a61e199e44cd12ec8ac809d3f9d'),
  verify('keryx', 'apps/desktop/src/components/markdownStream.ts',
    '93914d5b471da002a287e85794f7ded963140ae944f916e9df0770009f90ed09'),
  verify('duya', 'apps/cli/src/tui/engine/text/sanitize.ts',
    '0432b92b78f993bcbb8c46890a2d0e7a903ddc63d2b83ee6463fcfdc20f7c0ee'),
  verify('duya', 'LICENSE', 'f86f7ca6898ccd55e541ee28ffc11927988dab45f22ef246a980198821c51664'),
  verify('keryx', 'LICENSE', 'e7b818f840b05df7dc494927cae916ba8f5a5f5601f37cd6372096d7c01192c2'),
]);

// Keep Duya's sanitization, checkpoints and reference handling with the stock GFM grammar.
const stock = new URL('duya/stock.ts', cache);
const source = await readFile(duya, 'utf8');
await writeFile(stock, source
  .replace('import cjkFriendly from "marked-cjk-friendly";', '')
  .replace(', cjkFriendly()', '')
  .replace('../../../engine/text/sanitize.js', './sanitize.ts'));
const { IncrementalMarkdownLexer } = await import(stock);
const { emptyCache, renderStreaming } = await import(keryx);

export function duyaTokens() {
  const lexer = new IncrementalMarkdownLexer();
  return {
    update: (source) => lexer.update(source).tokens,
    get lastUpdate() {
      return lexer.lastUpdate;
    },
  };
}

export function keryxHtml() {
  const cache = emptyCache();
  let epoch = cache.epoch;
  let count = 0;
  let prefix = '';
  return {
    update(source) {
      const frame = renderStreaming(source, cache, marked.parser);
      if (epoch !== frame.epoch) {
        epoch = frame.epoch;
        count = 0;
        prefix = '';
      }
      while (count < frame.blocks.length) prefix += frame.blocks[count++];
      return prefix + frame.tail;
    },
    get resets() {
      return cache.epoch;
    },
  };
}
