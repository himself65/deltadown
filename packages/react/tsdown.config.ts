import { defineConfig } from 'tsdown';

export default defineConfig({
  entry: ['src/index.tsx'],
  platform: 'neutral',
  format: ['esm'],
  target: 'es2022',
  dts: true,
  clean: true,
  banner: { js: "'use client';" },
});
