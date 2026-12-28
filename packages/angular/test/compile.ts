import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

/** Compiles the components of the tests with `ngc`, against the built package. */
export default function compile() {
  const cwd = fileURLToPath(new URL('..', import.meta.url));
  execFileSync('pnpm', ['exec', 'ngc', '-p', 'tsconfig.test.json'], { cwd, stdio: 'inherit' });
}
