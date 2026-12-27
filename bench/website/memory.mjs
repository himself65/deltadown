// How much memory an assistant's long plan (`plan.mjs`) takes in the page, in Chromium with the
// production build of React: what is new on the heap while it is written, and what stays afterwards.
//
//   node memory.mjs [rounds]
import { writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { cpus } from 'node:os';
import { chromium } from 'playwright';
import { plan } from './plan.mjs';

const rounds = Number(process.argv[2] ?? 3);
const libraries = ['deltadown-styled', 'markdown-to-jsx', 'react-markdown', 'streamdown'];
const step = 24;
/** How often the memory is read while the plan is written. */
const points = 40;
const root = import.meta.dirname;
const median = (values) => values.toSorted((a, b) => a - b)[values.length >> 1];

async function measure(browser, library, text) {
  const context = await browser.newContext({ viewport: { width: 880, height: 800 } });
  const page = await context.newPage();
  page.on('pageerror', (error) => {
    throw error;
  });
  await page.setContent('<!doctype html><main id="message"></main>');
  await page.addScriptTag({ path: `${root}/dist/${library}.js` });
  const session = await context.newCDPSession(page);
  const heap = async () => {
    for (let i = 0; i < 3; i++) await session.send('HeapProfiler.collectGarbage');
    return (await session.send('Runtime.getHeapUsage')).usedSize;
  };
  /** Writes the updates `from` to `to` of an answer. */
  const stream = (part, from, to) =>
    page.evaluate(
      async ([text, step, from, to]) => {
        if (from === 0) window.start();
        const { port1, port2 } = new MessageChannel();
        for (let i = from + 1; i <= to; i++) {
          await new Promise((done) => {
            port1.onmessage = done;
            port2.postMessage(null);
          });
          window.show(text.slice(0, i * step));
        }
      },
      [part, step, from, to],
    );
  // The first short answer loads everything that a library loads once.
  await stream(text, 0, Math.ceil(2000 / step));
  const before = await heap();
  // The sampling profiler counts objects that are already gone, too.
  await session.send('HeapProfiler.startSampling', {
    samplingInterval: 16_384,
    includeObjectsCollectedByMajorGC: true,
    includeObjectsCollectedByMinorGC: true,
  });
  const sum = ({ selfSize, children }) => children.reduce((all, child) => all + sum(child), selfSize);
  const updates = Math.ceil(text.length / step);
  const at = (point) => Math.round((point * updates) / points);
  const line = [];
  for (let point = 0; point < points; point++) {
    await stream(text, at(point), at(point + 1));
    line.push(sum((await session.send('HeapProfiler.getSamplingProfile')).profile.head));
  }
  await session.send('HeapProfiler.stopSampling');
  const kept = (await heap()) - before;
  await context.close();
  return { line, kept };
}

const mb = (bytes) => (bytes / 1e6).toFixed(2);
let version;
// Load on the machine changes the time, but not the memory, so the libraries run side by side.
const results = await Promise.all(
  libraries.map(async (library) => {
    const browser = await chromium.launch();
    version = browser.version();
    const found = [];
    for (const locale of ['en', 'zh']) {
      const runs = [];
      for (let i = 0; i < rounds; i++) runs.push(await measure(browser, library, plan(locale)));
      const line = runs[0].line.map((_, i) => median(runs.map((run) => run.line[i])));
      found.push({ locale, library, created: line.at(-1), kept: median(runs.map((run) => run.kept)), line });
      console.log(locale, library, 'created', runs.map((run) => mb(run.line.at(-1))).join(' '), 'MB; kept', runs.map((run) => mb(run.kept)).join(' '), 'MB');
    }
    await browser.close();
    return found;
  }),
);
const about = {
  date: new Date().toISOString().slice(0, 10),
  machine: cpus()[0].model,
  chromium: version,
  versions: createRequire(import.meta.url)('./package.json').dependencies,
  rounds,
  step,
};
writeFileSync(`${root}/results/memory.json`, `${JSON.stringify({ about, results: results.flat() })}\n`);
