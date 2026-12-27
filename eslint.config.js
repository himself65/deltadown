import js from '@eslint/js';
import react from '@eslint-react/eslint-plugin';
import { defineConfig, globalIgnores } from 'eslint/config';
import hooks from 'eslint-plugin-react-hooks';
import globals from 'globals';
import tseslint from 'typescript-eslint';

export default defineConfig(
  globalIgnores([
    '**/dist/',
    '**/out/',
    '**/.next/',
    '**/.source/',
    '**/next-env.d.ts',
    '**/playwright-report/',
    '**/test-results/',
    // The drivers belong to recorded results. A recording keeps their digests.
    '**/bench/',
    '**/results/',
    'packages/deltadown/proofs/',
    // Code that the website shows. The frameworks are not installed here.
    'apps/website/samples/',
  ]),
  { linterOptions: { reportUnusedDisableDirectives: 'error', reportUnusedInlineConfigs: 'error' } },
  js.configs.recommended,
  { files: ['**/*.{js,mjs}'], languageOptions: { globals: globals.node } },
  {
    files: ['**/*.{ts,tsx}'],
    extends: [tseslint.configs.strictTypeChecked, tseslint.configs.stylisticTypeChecked],
    languageOptions: {
      parserOptions: { projectService: true, tsconfigRootDir: import.meta.dirname },
    },
  },
  {
    files: ['packages/react/**/*.{ts,tsx}', 'apps/**/*.{ts,tsx}'],
    extends: [react.configs['strict-type-checked'], hooks.configs.flat['recommended-latest']],
    // `eslint-plugin-react-hooks` has these rules too, and it comes from the React team.
    rules: Object.fromEntries(
      Object.keys(hooks.configs.flat['recommended-latest'].rules).map((rule) => [
        rule.replace('react-hooks', '@eslint-react'),
        'off',
      ]),
    ),
  },
  // The tests replace methods of Marked's prototypes and put them back.
  { files: ['packages/deltadown/test/**'], rules: { '@typescript-eslint/unbound-method': 'off' } },
  // The package also supports React 18, which has no `use` and no `<Context>` as a provider.
  { files: ['packages/react/**'], settings: { 'react-x': { version: '18.0.0' } } },
);
