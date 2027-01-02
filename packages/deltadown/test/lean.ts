// Programs in proofs/ that read JSON from standard input, one value in each line.
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';

const run = promisify(execFile);
const cwd = new URL('../proofs/', import.meta.url);

/** Lake compiles these programs. The interpreter of Lean would take more than ten times as long. */
export const build = (...programs: string[]) => run('lake', ['build', ...programs], { cwd });

/** The lines that this program writes for these values. */
export async function ask(program: string, values: unknown[]): Promise<string[]> {
  await build(program);
  const answer = run(`.lake/build/bin/${program}`, { cwd, maxBuffer: 1024 * 1024 * 1024 });
  answer.child.stdin?.end(values.map((value) => `${JSON.stringify(value)}\n`).join(''));
  return (await answer).stdout.trimEnd().split('\n');
}
