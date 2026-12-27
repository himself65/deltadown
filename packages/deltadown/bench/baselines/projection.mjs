// Keep the upstream implementation, notices and the benchmark-only helper in an ignored directory.
import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';

const root = new URL('./.projection/', import.meta.url);
export const revisions = { haarness: 'haarness/haarness/9b5f594ef46b24734fcb68d5071b0c26c8280c88' };

async function verify(path, digest) {
  const file = new URL(path.split('/').at(-1), root);
  const hash = (s) => createHash('sha256').update(s).digest('hex');
  const prior = await readFile(file).catch((e) => {
    if (e.code !== 'ENOENT') throw e;
  });
  if (prior && hash(prior) === digest) return prior;
  const url = 'https://raw.githubusercontent.com/' + revisions.haarness + '/' + path;
  const response = await fetch(url, { signal: AbortSignal.timeout(30_000) });
  if (!response.ok) throw new Error('HTTP ' + response.status + ' at ' + url);
  const bytes = new Uint8Array(await response.arrayBuffer());
  if (hash(bytes) !== digest) throw new Error('Source digest mismatch at ' + url);
  await writeFile(file, bytes);
  return bytes;
}

await mkdir(root, { recursive: true });
const [source] = await Promise.all([
  verify('apps/desktop/src/renderer/markdown-project.ts',
    'e20b8212f2c8a949881eeff80c16aa4276e944578c04d9a9c919a9cb9ec56b38'),
  verify('LICENSE', 'cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30'),
]);
const adapter = new URL('benchmark.ts', root);
// Single module instance for both conditions. Only the fresh-cache control
// calls this extra function, before timing and before the first write.
await writeFile(adapter, new TextDecoder().decode(source) +
  '\n// Local benchmark addition.\nexport function clearForStream() { cache.clear(); bytes = 0; }\n');
const { projectMarkdown, clearForStream } = await import(adapter);

// Reuse the HTML through the previous stable cut when upstream itself
// copied those blocks by identity. The caller always gets the whole HTML.
function renderer(clear) {
  if (clear) clearForStream();
  let previous;
  let prefix = '';
  return {
    update(source) {
      const next = projectMarkdown(previous, source, true, false);
      let kept = previous?.tail ?? 0;
      if (kept && (next.tail < kept || next.blocks[kept - 1] !== previous.blocks[kept - 1])) {
        kept = 0;
        prefix = '';
      }
      let html = prefix;
      for (let i = kept; i < next.blocks.length; i++) {
        html += next.blocks[i].html;
        if (i + 1 === next.tail) prefix = html;
      }
      previous = next;
      return html;
    },
  };
}

export const fresh = () => renderer(true);
export const shared = () => renderer(false);
