// Pinned, benchmark-only extraction. See webagent.md for the adapter contract.
import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';

const directory = new URL('./.webagent/', import.meta.url);
export const revisions = { webagent: 'LelouchHe/webagent/ce2d5c89e165f028d59714156de0ce1c96a6809b' };

async function verify(path, digest) {
  const file = new URL(path.split('/').at(-1), directory);
  const hash = (bytes) => createHash('sha256').update(bytes).digest('hex');
  const cached = await readFile(file).catch((e) => {
    if (e.code !== 'ENOENT') throw e;
  });
  if (cached && hash(cached) === digest) return cached.toString('utf8');
  const url = 'https://raw.githubusercontent.com/' + revisions.webagent + '/' + path;
  const response = await fetch(url, { signal: AbortSignal.timeout(30_000) });
  if (!response.ok) throw new Error('HTTP ' + response.status + ' at ' + url);
  const bytes = Buffer.from(await response.arrayBuffer());
  if (hash(bytes) !== digest) throw new Error('Source digest mismatch at ' + url);
  await writeFile(file, bytes);
  return bytes.toString('utf8');
}

await mkdir(directory, { recursive: true });
const [source, math, license] = await Promise.all([
  verify('public/js/markdown-stream.ts',
    'eb8c1a5398d088ce815b78260d17df5ec12651e99505dd02b6b9a9601865f175'),
  verify('public/js/math.ts',
    'b91f9157b8b57ef7c190120fe172e5da376188c8a4c3a06d26e70aa9eced3da9'),
  verify('LICENSE',
    '46fed743b9d3bb4d0e536e72624d4e59ae1ffc09c9195ca970f5d0712116a9a9'),
]);

// Use the original function bodies and constants, without installing the
// application's math renderer or loading any browser modules.
const lines = (s, first, last) => s.split('\n').slice(first - 1, last).join('\n');
const lexer = new URL('lexer.ts', directory);
await writeFile(lexer, [
  '/*\n' + license + '*/',
  lines(source, 16, 23),
  lines(math, 31, 84),
  lines(source, 346, 363),
  lines(source, 388, 628),
  'export { incrementalLex };',
  '',
].join('\n'));
const { incrementalLex } = await import(lexer);
const now = () => performance.now();

export function webagentTokens(observe) {
  const cache = [];
  const cacheTypes = [];
  const memoLinks = {};
  const retained = [];
  return {
    update(source) {
      const result = incrementalLex(cache, cacheTypes, source, memoLinks, now);
      observe?.(result);
      const { blocks, prefixBlockCount } = result;
      const tokens = [];
      // All freshly lexed groups share this tail lexer's complete links map.
      // A tokenless input has no group from which to read it.
      const tail = blocks[prefixBlockCount];
      tokens.links = tail ? tail.tokens.links : Object.create(null);
      for (let i = 0; i < blocks.length; i++) {
        const block = blocks[i];
        // Mirror updateMarkdownStream's raw/type state even on raw hits.
        if (cache[i] !== block.raw) {
          cache[i] = block.raw;
          cacheTypes[i] = block.type;
        }
        // Only null means the lexer omitted the tokens. Prefer new tokens
        // even if the raw string happens to match an earlier block.
        if (block.tokens !== null) retained[i] = block.tokens;
        for (const token of retained[i]) tokens.push(token);
      }
      cache.length = cacheTypes.length = retained.length = blocks.length;
      return tokens;
    },
  };
}
