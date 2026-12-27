// Published engine and document modules. See flowdown.md for the two renderers.
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { marked } from 'marked';

const cache = new URL('./.flowdown/', import.meta.url);
const archive = new URL('flowdown-0.13.1.tgz', cache);
export const revisions = {
  flowdown: 'localixai/flowdown/1a1bdbc1c19ecbb86d212914434cbb969047fb2a',
  tarball: 'https://registry.npmjs.org/@localix-ai/flowdown/-/flowdown-0.13.1.tgz',
  sha256: 'fbe383b3a5f6892c42d3d31c0eb64a8b56bec06bfdb16de495108540162b44f2',
  licenseSha256: '8463eece7515a7753b76f781eab23d06065105a809d3e6ae8153b43da4a48a97',
};

const digest = (data) => createHash('sha256').update(data).digest('hex');
async function verifiedArchive() {
  const bytes = await readFile(archive).catch((error) => {
    if (error.code !== 'ENOENT') throw error;
  });
  if (bytes && digest(bytes) === revisions.sha256) return bytes;
  const response = await fetch(revisions.tarball, { signal: AbortSignal.timeout(30_000) });
  if (!response.ok) throw new Error(`HTTP ${response.status} at ${revisions.tarball}`);
  const downloaded = new Uint8Array(await response.arrayBuffer());
  if (digest(downloaded) !== revisions.sha256) throw new Error('Flowdown archive digest mismatch');
  await writeFile(archive, downloaded);
  return downloaded;
}

await mkdir(cache, { recursive: true });
execFileSync('tar', ['-xzf', '-'], { cwd: cache, input: await verifiedArchive() });
if (digest(await readFile(new URL('package/LICENSE', cache))) !== revisions.licenseSha256) {
  throw new Error('Flowdown MIT notice digest mismatch');
}
const { createDocument } = await import(new URL('package/dist/document/index.js', cache));
const { parse, toHtml } = await import(new URL('package/dist/engine/index.js', cache));

// Flowdown gives unchanged blocks stable object identities. Keep each cache local to one stream.
function snapshots(document, render) {
  const fragments = new WeakMap();
  function fragment(block) {
    const saved = fragments.get(block);
    if (saved !== undefined) return saved;
    const html = render(block);
    fragments.set(block, html);
    return html;
  }
  return {
    update(source) {
      return document.update(source).blocks.map(fragment).join('');
    },
  };
}

export function flowdownHtml() {
  return snapshots(createDocument({ refs: true }),
    (block) => toHtml(parse(block.source, { refs: block.refs })));
}

// Local composition. In default mode the document keeps sources with definitions together.
export function flowdownStockHtml() {
  return snapshots(createDocument(), (block) => marked.parse(block.source));
}
