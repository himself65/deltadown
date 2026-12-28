import { defineConfig } from 'vitest/config';

export default defineConfig({
  // Like Node.js itself, which gets the fast paths at once.
  ssr: { resolve: { conditions: ['node'] } },
  test: {
    include: ['test/**/*.test.ts'],
    environment: 'node',
  },
});
