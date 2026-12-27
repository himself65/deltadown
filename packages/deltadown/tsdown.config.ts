import { defineConfig, type UserConfig } from 'tsdown';

const shared: UserConfig = {
  platform: 'neutral',
  format: ['esm'],
  target: 'es2022',
  tsconfig: 'tsconfig.lib.json',
  dts: true,
  deps: { neverBundle: ['marked'] },
};

export default defineConfig([
  { ...shared, entry: ['src/index.ts'], clean: ['dist/index.*'] },
  {
    ...shared,
    entry: { view: 'src/view/index.ts' },
    clean: ['dist/view.*'],
    // The lexer stays one file. The view loads it from there.
    plugins: [
      {
        name: 'lexer',
        resolveId: (id) => (id === '../index.js' ? { id: './index.js', external: true } : null),
      },
    ],
  },
]);
