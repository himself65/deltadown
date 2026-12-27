import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';

// Cache pinned source and its license together, outside the published package.
export async function fetchPinned(root, revision, files) {
  await mkdir(root, { recursive: true });
  const hash = (bytes) => createHash('sha256').update(bytes).digest('hex');
  await Promise.all(Object.entries(files).map(async ([path, digest]) => {
    const file = new URL(path.split('/').at(-1), root);
    const prior = await readFile(file).catch((error) => {
      if (error.code !== 'ENOENT') throw error;
    });
    if (prior && hash(prior) === digest) return;
    const url = 'https://raw.githubusercontent.com/' + revision + '/' + path;
    const response = await fetch(url, { signal: AbortSignal.timeout(30_000) });
    if (!response.ok) throw new Error('HTTP ' + response.status + ' at ' + url);
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (hash(bytes) !== digest) throw new Error('Source digest mismatch at ' + url);
    await writeFile(file, bytes);
  }));
}
