import { defineConfig } from 'tsdown';

export default defineConfig({
  entry: [
    'src/index.tsx',
    'src/html.ts',
    'src/math.tsx',
    'src/code.tsx',
    'src/mermaid.tsx',
    'src/unified.tsx',
    'src/ui.tsx',
  ],
  platform: 'neutral',
  format: ['esm'],
  target: 'es2022',
  dts: true,
  clean: true,
  banner: { js: "'use client';" },
});
