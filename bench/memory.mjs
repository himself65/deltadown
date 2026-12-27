import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { mkdirSync, writeFileSync } from 'node:fs';
import { cases } from '../fixtures/cases.ts';
import { arms } from './arms.mjs';

// One cold child for each stream. Sampling and forced collections are
// deliberately outside the timing harness. Retain the latest snapshot.
const [, , id, name] = process.argv;
if (id) {
  const { chunks } = cases().find((x) => x.id === id);
  const stream = await arms[name]();
  global.gc();
  const before = process.memoryUsage().heapUsed;
  let peak = before,
    output;
  for (const chunk of chunks) {
    output = stream.write(chunk);
    peak = Math.max(peak, process.memoryUsage().heapUsed);
  }
  globalThis.keep = [output, stream];
  global.gc();
  const retained = process.memoryUsage().heapUsed - before;
  console.log(JSON.stringify({ retained, sampledPeak: peak - before }));
} else {
  // Keep hashing and fixture preparation out of the cold heap samples.
  const { fingerprint } = await import('./fingerprint.mjs');
  const rows = {};
  for (const { id } of cases()) {
    rows[id] = {};
    for (const name of Object.keys(arms)) {
      const p = spawnSync(
        process.execPath,
        ['--expose-gc', fileURLToPath(import.meta.url), id, name],
        { encoding: 'utf8' },
      );
      if (p.status !== 0) throw new Error(p.stderr);
      rows[id][name] = JSON.parse(p.stdout);
    }
    console.log(id, rows[id].incremental);
    rows[id].incremental.fingerprint = fingerprint;
  }
  mkdirSync('results', { recursive: true });
  writeFileSync('results/memory.json', JSON.stringify(rows, null, 2) + '\n');
}
