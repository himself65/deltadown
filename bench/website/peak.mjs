// How high the heap of the page gets while an assistant's long plan (`plan.mjs`) is written, in
// Chromium with the production build of React. An update comes every 16 ms, so the browser has the
// pauses to clean up that it has in a chat. What is not cleaned up yet counts too.
//
//   node peak.mjs [rounds]
import { writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { cpus } from 'node:os';
import { chromium } from 'playwright';
import { plan } from './plan.mjs';

const rounds = Number(process.argv[2] ?? 5);
const libraries = ['deltadown-styled', 'markdown-to-jsx', 'react-markdown', 'streamdown'];
const step = 24;
/** Milliseconds between two updates. */
const pause = 16;
const root = import.meta.dirname;
const median = (values) => values.toSorted((a, b) => a - b)[values.length >> 1];
let version;

/** The most bytes on the heap after an update, above what was there before the first. */
async function measure(library, text) {
  // A heap that has grown once is cleaned up less often, so each round has a browser of its own.
  const browser = await chromium.launch({ args: ['--enable-precise-memory-info'] });
  version = browser.version();
  const page = await browser.newPage({ viewport: { width: 880, height: 800 } });
  page.on('pageerror', (error) => {
    throw error;
  });
  await page.setContent('<!doctype html><main id="message"></main>');
  await page.addScriptTag({ path: `${root}/dist/${library}.js` });
  const stream = (part) =>
    page.evaluate(
      async ([text, step, pause]) => {
        window.start();
        let most = 0;
        for (let end = step; end < text.length + step; end += step) {
          await new Promise((done) => setTimeout(done, pause));
          window.show(text.slice(0, end));
          most = Math.max(most, performance.memory.usedJSHeapSize);
        }
        return most;
      },
      [part, step, pause],
    );
  // The first short answer loads everything that a library loads once.
  await stream(text.slice(0, 2000));
  const session = await page.context().newCDPSession(page);
  for (let i = 0; i < 3; i++) await session.send('HeapProfiler.collectGarbage');
  const before = (await session.send('Runtime.getHeapUsage')).usedSize;
  const peak = (await stream(text)) - before;
  await browser.close();
  return peak;
}

const mb = (bytes) => (bytes / 1e6).toFixed(1);
const results = await Promise.all(
  libraries.map(async (library) => {
    const found = [];
    for (const locale of ['en', 'zh']) {
      const runs = [];
      for (let i = 0; i < rounds; i++) runs.push(await measure(library, plan(locale)));
      found.push({ locale, library, peak: median(runs) });
      console.log(locale, library, 'peak', runs.map(mb).join(' '), 'MB');
    }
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
  pause,
};
writeFileSync(`${root}/results/peak.json`, `${JSON.stringify({ about, results: results.flat() })}\n`);
