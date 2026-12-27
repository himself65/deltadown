// Build the pre-optimization revision with the same bundler and Marked peer.
// Only extract source/config from this pinned local commit, never install
// old dependencies or run historical package scripts.
import { execFileSync } from 'node:child_process';
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const builds = {
  '--p6': ['.p6', '33aed7c96eb19a724b24493b14f76c40082588ee'],
  '--pre-fix': ['.pre-fix', 'd8692f469b3d8fd7c40c1645153dc36fb2c92701'],
  '--p5': ['.p5', '58f0f299f8e957d53a297ae57c6c82f4e2f422f2'],
  '--p4': ['.p4', 'e79c5aef8f17817ed46330ab0682bb7a0cafa434'],
  '--p1': ['.prior', 'bc84fdff0a9c0bed57b880753447e4c622f13448'],
  '--p2': ['.p2', '7b89759a93111d5c22c916bbcf26a1d8435ccc26'],
  '--p3': ['.p3', '722d2873200977c380f9601277b58724ae8341fa'],
};
const [directory, revision] = builds[process.argv[2] ?? '--p1'];
const cwd = fileURLToPath(new URL('./' + directory + '/', import.meta.url));
const tsdown = fileURLToPath(new URL('../../../../node_modules/.bin/tsdown', import.meta.url));
// These revisions have the library at the root of the repository.
const repository = fileURLToPath(new URL('../../../../', import.meta.url));
mkdirSync(cwd, { recursive: true });
const source = execFileSync('git', [
  'archive', revision, 'src', 'tsconfig.lib.json', 'tsdown.config.ts', 'package.json',
], { cwd: repository });
execFileSync('tar', ['-xf', '-'], { cwd, input: source });
execFileSync(tsdown, [], { cwd, stdio: 'inherit' });
