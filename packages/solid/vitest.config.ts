import { defineConfig } from 'vitest/config';

// Solid has other files for the server. Its `package.json` chooses them by these conditions.
export default defineConfig({
  test: {
    projects: [
      {
        resolve: { conditions: ['browser', 'development'] },
        test: {
          name: 'browser',
          include: ['test/solid.test.ts', 'test/hydrate.test.ts'],
          environment: 'happy-dom',
          // Files that Vite does not touch would get the conditions of Node.js.
          server: { deps: { inline: [/solid/] } },
        },
      },
      { test: { name: 'server', include: ['test/server.test.ts'], environment: 'node' } },
    ],
  },
});
