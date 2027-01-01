// Programs in proofs/ that read JSON from standard input, one value in each line.
import { execFile } from 'node:child_process';

/** The lines that this program writes for these values. */
export function ask(program: string, values: unknown[]): Promise<string[]> {
  return new Promise((resolve, reject) => {
    const child = execFile(
      'lake',
      ['env', 'lean', '-DwarningAsError=true', '--run', program],
      {
        cwd: new URL('../proofs/', import.meta.url),
        encoding: 'utf8',
        maxBuffer: 1024 * 1024 * 1024,
      },
      (error, stdout) => {
        if (error) reject(new Error(`${program} stopped`, { cause: error }));
        else resolve(stdout.trimEnd().split('\n'));
      },
    );
    child.stdin?.end(values.map((value) => `${JSON.stringify(value)}\n`).join(''));
  });
}
