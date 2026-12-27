import { fileURLToPath } from 'node:url';
import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    include: ['test/*.test.ts'],
    environment: 'happy-dom',
    globalSetup: 'test/compile.ts',
    // Links the published format in place of the Angular CLI.
    setupFiles: '@angular/compiler',
    // Only the compiler of Angular understands signal inputs, so the tests use what it wrote.
    alias: [
      {
        find: './components.js',
        replacement: fileURLToPath(new URL('test/dist/components.js', import.meta.url)),
      },
    ],
  },
});
