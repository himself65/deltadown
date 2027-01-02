// Runs the comparisons between the Lean programs in proofs/ and the implementation: every file here
// that ends with -model.ts. Each has a process of its own, and as many run at the same time as the
// computer has cores.
import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { access, readdir, rm } from 'node:fs/promises';
import { availableParallelism } from 'node:os';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { build } from './lean.ts';

const run = promisify(execFile);
const suffix = '-model.ts';
const names = new Set([
  // These take longest, so they come first.
  ...['settle', 'cut', 'whole', 'list', 'block', 'quick', 'edit', 'stream', 'marked', 'render'],
  ...['label-case', 'vectors'],
]);
for (const file of await readdir(new URL('.', import.meta.url)))
  if (file.endsWith(suffix)) names.add(file.slice(0, -suffix.length));
// This one is a part of syntax.test.ts.
names.delete('syntax');
// A lost file is an error, even if nobody misses what it prints.
assert.equal(names.size, 60, 'Change this number with each comparison that is added or removed.');
const queue = [...names];

// Lake keeps what it built of a module that is no longer there, so a program could still import it.
const proofs = new URL('../proofs/', import.meta.url);
const built = new URL('.lake/build/lib/lean/', proofs);
for (const file of await readdir(built, { recursive: true }).catch(() => []))
  if (file.endsWith('.olean'))
    await access(new URL(file.replace(/olean$/, 'lean'), proofs)).catch(() =>
      rm(new URL(file, built)),
    );

// Two builds at the same time would write the same files.
await build('MarkedVectors', 'RenderVectors', 'SettleVectors', 'StreamVectors');

const stop = new AbortController();
const minutes = 4;
async function work(): Promise<void> {
  for (let name = queue.shift(); name; name = queue.shift()) {
    const file = fileURLToPath(new URL(name + suffix, import.meta.url));
    const limits = { signal: stop.signal, timeout: minutes * 60_000 };
    const { stdout, stderr } = await run(process.execPath, [file], limits).catch(
      (cause: unknown) => {
        throw new Error(`${name}${suffix} fails or takes more than ${String(minutes)} minutes.`, {
          cause,
        });
      },
    );
    process.stderr.write(stderr);
    process.stdout.write(stdout);
    assert.ok(stdout.trim(), `${name}${suffix} does not say what it has compared.`);
  }
}
try {
  await Promise.all(Array.from({ length: availableParallelism() }, work));
} finally {
  stop.abort();
}
