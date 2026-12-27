// Download the pinned files and their licenses into the benchmark's private cache.
// Node strips the type annotations on import. See the two relative import paths below.
import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';

const sources = [
  {
    name: 'vecto',
    revision: 'vectojs/vectojs/a14830681a5ccbeb2ddcf0e2f23e8f137f14e72a',
    files: {
      LICENSE: 'ebae71681c833989159c1d26097bce406586ada1abdafbf4ffc8c83c49ce41c4',
      'packages/markdown/src/incrementalLex.ts':
        'bd956c813649b1dd104667957cc4c54d5dce71b53fe8c7b431d50e2d6b19d1f4',
    },
  },
  {
    name: 'vecto-main',
    revision: 'vectojs/vectojs/571430dfd3ec5cad09690ad5d917dabc18251a59',
    files: {
      LICENSE: 'ebae71681c833989159c1d26097bce406586ada1abdafbf4ffc8c83c49ce41c4',
      'packages/markdown/src/incrementalLex.ts':
        'cfa18418ebe77090fa74279568642a1193f02203a0e6f09dd57df036d9fa7db6',
      'packages/markdown/src/markdown-container.ts':
        '81dc2c3de7b88d461940100ab622ff18cbb1071f85f1b8571d36200343226acb',
      'packages/markdown/src/markdown-footnote.ts':
        'b795217178cccea6e629a9951812c5fac898a0edc82546ed2cd04e32ea71c6fb',
    },
  },
  {
    name: 'hawk',
    revision: 'codex-team/hawk.garage/022b570c8eed65280595078f04c25f1a089cb6f7',
    files: {
      LICENSE: '89081bae0582d32d6f8420692289826c4c3a571f8406a0068c3c977d9981c1a1',
      'src/utils/markdown.ts': 'e2ce70770821f19c3ba10606da5e112b6c9ac06b246a237043be47909eeba151',
    },
  },
];

function sha256(bytes) {
  return createHash('sha256').update(bytes).digest('hex');
}

for (const { name, revision, files } of sources) {
  const directory = new URL(`./.vecto-hawk/${name}/`, import.meta.url);
  await mkdir(directory, { recursive: true });
  for (const [path, expected] of Object.entries(files)) {
    const output = new URL(path.split('/').at(-1), directory);
    const cached = await readFile(output).catch((error) => {
      if (error.code !== 'ENOENT') throw error;
    });
    if (cached && sha256(cached) === expected) continue;
    const url = `https://raw.githubusercontent.com/${revision}/${path}`;
    const response = await fetch(url, { signal: AbortSignal.timeout(30_000) });
    if (!response.ok) throw new Error(`HTTP ${response.status} at ${url}`);
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (sha256(bytes) !== expected) throw new Error(`Source digest mismatch at ${url}`);
    await writeFile(output, bytes);
  }
  if (name === 'vecto-main') {
    // Node ESM requires explicit extensions. Keep the original file for verification.
    const source = await readFile(new URL('incrementalLex.ts', directory), 'utf8');
    const runnable = source
      .replace("from './markdown-container'", "from './markdown-container.ts'")
      .replace("from './markdown-footnote'", "from './markdown-footnote.ts'");
    await writeFile(new URL('runnable.ts', directory), runnable);
  }
  console.log(`Verified ${revision}`);
}
