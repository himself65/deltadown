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
  {
    ...shared,
    // Only `fast` has the fast paths. `index` loads it later, and `eager` at once.
    entry: ['src/index.ts', 'src/fast.ts', 'src/eager.ts'],
    clean: ['dist/*', '!dist/view*'],
  },
  {
    ...shared,
    entry: { view: 'src/view/index.ts', 'view-eager': 'src/view/eager.ts' },
    clean: ['dist/view*'],
    // There is only one lexer. The view loads it from there.
    plugins: [
      {
        name: 'lexer',
        resolveId: (id) =>
          id === '../index.js' || id === '../eager.js' ? { id: id.slice(1), external: true } : null,
      },
    ],
  },
]);
