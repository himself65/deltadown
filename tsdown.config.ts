import { defineConfig } from 'tsdown';

export default defineConfig({
  entry: ['src/index.ts'],
  platform: 'neutral',
  format: ['esm'],
  target: 'es2022',
  tsconfig: 'tsconfig.lib.json',
  dts: true,
  clean: true,
  deps: { neverBundle: ['marked'] },
});
