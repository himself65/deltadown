// Build the pre-optimization revision with the same bundler and Marked peer.
// Only extract source/config from this pinned local commit, never install
// old dependencies or run historical package scripts.
import { execFileSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const revision = 'bc84fdff0a9c0bed57b880753447e4c622f13448';
const cwd = fileURLToPath(new URL('./.prior/', import.meta.url));
const tsdown = fileURLToPath(new URL('../../node_modules/.bin/tsdown', import.meta.url));
mkdirSync(cwd, { recursive: true });
const source = execFileSync('git', [
  'archive', revision, 'src', 'tsconfig.lib.json', 'tsdown.config.ts', 'package.json',
]);
execFileSync('tar', ['-xf', '-'], { cwd, input: source });
execFileSync(tsdown, [], { cwd, stdio: 'inherit' });
