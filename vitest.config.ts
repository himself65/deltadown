import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    include: ['test/**/*.test.ts', 'demo/src/**/*.test.ts'],
    environment: 'node',
  },
});
