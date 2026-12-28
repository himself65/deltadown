import { fileURLToPath } from 'node:url';
import { defineConfig } from 'vitest/config';

// React Native is written in Flow and needs a device. The tests draw its components as elements.
export default defineConfig({
  resolve: {
    alias: { 'react-native': fileURLToPath(new URL('test/native.tsx', import.meta.url)) },
  },
  test: {
    include: ['test/**/*.test.tsx'],
    environment: 'happy-dom',
    // Every prefix of a text is drawn twice, which takes a small machine more than five seconds.
    testTimeout: 30_000,
  },
});
