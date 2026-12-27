// Build the pre-optimization revision with the same bundler and Marked peer.
// Only extract source/config from this pinned local commit, never install
// old dependencies or run historical package scripts.
import { execFileSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const revision = '0ef7d7a8c3500876894a5e9f3bad26164c1a46ea';
const cwd = fileURLToPath(new URL('./.prior/', import.meta.url));
const tsdown = fileURLToPath(new URL('../../node_modules/.bin/tsdown', import.meta.url));
mkdirSync(cwd, { recursive: true });
const source = execFileSync('git', [
  'archive', revision, 'src', 'tsconfig.lib.json', 'tsdown.config.ts', 'package.json',
]);
execFileSync('tar', ['-xf', '-'], { cwd, input: source });
execFileSync(tsdown, [], { cwd, stdio: 'inherit' });
