// How much memory the parsers take in Node, without drawing anything, while 20 answers are written:
// what is new on the heap, and what stays afterwards with the last result. Each parser has its own
// process. Native code is not on this heap.
//
//   node parser-memory.mjs [rounds]
import { execFile } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { Session } from 'node:inspector/promises';
import { createRequire } from 'node:module';
import { cpus } from 'node:os';
import { promisify } from 'node:util';
import { parsers } from './parsers.mjs';
import { answer } from './texts.mjs';

const step = 24;
const text = answer.repeat(20);
const median = (values) => values.toSorted((a, b) => a - b)[values.length >> 1];
const sum = ({ selfSize, children }) => children.reduce((all, child) => all + sum(child), selfSize);

function stream(start, text) {
  const write = start();
  let result;
  for (let end = step; end < text.length + step; end += step)
    result = write(text.slice(end - step, end), text.slice(0, end));
  // The stream belongs to what stays: it has to be there for the next write.
  return [write, result];
}

async function measure({ load }) {
  const start = await load();
  // The first answers load and compile everything that is only needed once.
  for (let i = 0; i < 3; i++) stream(start, answer);
  const session = new Session();
  session.connect();
  const heap = () => {
    for (let i = 0; i < 3; i++) globalThis.gc();
    return process.memoryUsage().heapUsed;
  };
  const before = heap();
  // The sampling profiler counts objects that are already gone, too.
  await session.post('HeapProfiler.startSampling', {
    samplingInterval: 16_384,
    includeObjectsCollectedByMajorGC: true,
    includeObjectsCollectedByMinorGC: true,
  });
  const last = stream(start, text);
  const { profile } = await session.post('HeapProfiler.stopSampling');
  const created = sum(profile.head);
  const kept = heap() - before;
  if (!last[1]) throw new Error('no result');
  return { created, kept };
}

if (process.env.PARSER) {
  console.log(JSON.stringify(await measure(parsers[process.env.PARSER])));
} else {
  const rounds = Number(process.argv[2] ?? 3);
  const run = promisify(execFile);
  // Load on the machine changes the time, but not the memory, so the parsers run side by side.
  const found = await Promise.all(
    Object.keys(parsers).map(async (name) => {
      const runs = [];
      for (let i = 0; i < rounds; i++) {
        const { stdout } = await run(process.execPath, ['--expose-gc', import.meta.filename], {
          env: { ...process.env, PARSER: name },
        });
        runs.push(JSON.parse(stdout));
      }
      const mb = (bytes) => (bytes / 1e6).toFixed(2);
      console.log(name.padEnd(24), 'created', runs.map((run) => mb(run.created)).join(' '), 'MB; kept', runs.map((run) => mb(run.kept)).join(' '), 'MB');
      return [name, { created: median(runs.map((run) => run.created)), kept: median(runs.map((run) => run.kept)) }];
    }),
  );
  const about = {
    date: new Date().toISOString().slice(0, 10),
    machine: cpus()[0].model,
    node: process.version,
    versions: createRequire(import.meta.url)('./package.json').dependencies,
    rounds,
    step,
    characters: text.length,
  };
  writeFileSync(`${import.meta.dirname}/results/parser-memory.json`, `${JSON.stringify({ about, results: Object.fromEntries(found) }, null, 2)}\n`);
}
