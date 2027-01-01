// Runs the comparisons between the Lean programs in proofs/ and the implementation. Each has a
// process of its own, and as many run at the same time as the computer has cores.
import { execFile } from 'node:child_process';
import { availableParallelism } from 'node:os';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { build } from './lean.ts';

const run = promisify(execFile);
const names = [
  // These take longest, so they come first.
  ...['settle', 'cut', 'whole', 'list', 'block', 'quick', 'edit', 'stream', 'marked', 'render'],
  ...['label-case', 'vectors'],
  ...['checkpoint', 'link-run', 'task', 'loose', 'nested', 'phrase', 'pipe', 'table-exit'],
  ...['label', 'closing', 'cell', 'code-label', 'retry', 'rewind', 'list-edit', 'anchor'],
  ...['tag-cursor', 'tag-edit', 'tag-mask', 'flat-tags', 'tag-pipes', 'dialect', 'tag'],
  ...['text-head', 'inline-replay', 'tilde', 'interrupt', 'shortcut', 'log-marker', 'cjk'],
  ...['adjacent', 'item-body', 'quote-lines', 'read-budget', 'definition-run', 'prose-break'],
  ...['adopt', 'marker-prefix', 'html-gap', 'continuation', 'affected', 'block-cut', 'label-end'],
  ...['marker', 'sibling', 'item-tail', 'item-reopen', 'tight-sibling'],
];

// Two builds at the same time would write the same files.
await build('MarkedVectors', 'RenderVectors', 'SettleVectors', 'StreamVectors');

const stop = new AbortController();
async function work(): Promise<void> {
  for (let name = names.shift(); name; name = names.shift()) {
    const file = fileURLToPath(new URL(`${name}-model.ts`, import.meta.url));
    const { stdout } = await run(process.execPath, [file], { signal: stop.signal });
    process.stdout.write(stdout);
  }
}
try {
  await Promise.all(Array.from({ length: availableParallelism() }, work));
} finally {
  stop.abort();
}
