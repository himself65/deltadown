import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';
import pkg from '../../packages/deltadown/package.json' with { type: 'json' };

// The static site can be served from any directory with a trailing slash.
// Use an explicit base for hosts which strip the trailing slash.
export default defineConfig({
  base: './',
  plugins: [
    react(),
    {
      // Vite lists the main JS chunk separately. Include the worker peer
      // and the two self-hosted fonts as well.
      name: 'worker-and-font-licenses',
      generateBundle() {
        for (const name of [
          'marked',
          '@fontsource-variable/geist',
          '@fontsource-variable/geist-mono',
        ]) {
          this.emitFile({
            type: 'asset',
            fileName: `licenses/${String(name.split('/').at(-1))}.txt`,
            source: readFileSync(
              new URL(`../../node_modules/${name}/LICENSE`, import.meta.url),
              'utf8',
            ),
          });
        }
      },
    },
  ],
  define: { __MARKED_VERSION__: JSON.stringify(pkg.peerDependencies.marked) },
  resolve: {
    alias: {
      // The demo measures the fast paths, so it has them from the start.
      deltadown: fileURLToPath(new URL('../../packages/deltadown/src/eager.ts', import.meta.url)),
    },
  },
  worker: { format: 'es' },
  build: { target: 'es2022', license: { fileName: 'licenses.md' } },
});
