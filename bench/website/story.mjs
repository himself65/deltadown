// How long each update takes while an assistant writes a long plan (`plan.mjs`): from the text so far
// to the DOM, in Chromium with the production build of React. Chromium slows the processor down,
// because most readers have a slower one than this machine.
//
//   node story.mjs [rounds] [slowdown]
import { writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { cpus } from 'node:os';
import { chromium } from 'playwright';
import { plan } from './plan.mjs';

const [rounds = 5, slowdown = 2] = process.argv.slice(2).map(Number);
const libraries = ['deltadown-styled', 'markdown-to-jsx', 'react-markdown', 'streamdown'];
const locales = ['en', 'zh'];
const step = 24;
const root = import.meta.dirname;
const median = (values) => values.toSorted((a, b) => a - b)[values.length >> 1];

async function open(library) {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 880, height: 800 } });
  page.on('pageerror', (error) => {
    throw error;
  });
  await page.route('**/*', (route) =>
    route.request().url() === 'https://bench.test/'
      ? route.fulfill({
          contentType: 'text/html; charset=utf-8',
          // An isolated page has a clock with steps of 5 µs.
          headers: { 'cross-origin-opener-policy': 'same-origin', 'cross-origin-embedder-policy': 'require-corp' },
          body: '<!doctype html><main id="message"></main>',
        })
      : route.abort(),
  );
  await page.goto('https://bench.test/');
  await page.addScriptTag({ path: `${root}/dist/${library}.js` });
  const session = await page.context().newCDPSession(page);
  await session.send('Emulation.setCPUThrottlingRate', { rate: slowdown });
  return { browser, page };
}

const stream = (page, text) =>
  page.evaluate(
    async ([text, step]) => {
      window.start();
      const { port1, port2 } = new MessageChannel();
      const times = [];
      for (let end = step; end < text.length + step; end += step) {
        await new Promise((done) => {
          port1.onmessage = done;
          port2.postMessage(null);
        });
        times.push(window.show(text.slice(0, end)));
      }
      return times;
    },
    [text, step],
  );

const results = [];
let version;
for (const library of libraries) {
  const { browser, page } = await open(library);
  version = browser.version();
  for (const locale of locales) {
    const text = plan(locale);
    await stream(page, text);
    const runs = [];
    for (let i = 0; i < rounds; i++) runs.push(await stream(page, text));
    const times = runs[0].map((_, i) => Number(median(runs.map((run) => run[i])).toFixed(3)));
    results.push({ locale, library, times });
    const sorted = times.toSorted((a, b) => a - b);
    const late = times.filter((ms) => ms > 1000 / 120).length;
    console.log(locale, library, {
      p50: sorted[sorted.length >> 1],
      p95: sorted[Math.floor(sorted.length * 0.95)],
      max: sorted.at(-1),
      'longer than a frame': `${late} of ${times.length}`,
    });
  }
  await browser.close();
}

const { dependencies } = createRequire(import.meta.url)('./package.json');
const about = {
  date: new Date().toISOString().slice(0, 10),
  machine: cpus()[0].model,
  chromium: version,
  versions: dependencies,
  rounds,
  slowdown,
  step,
};
writeFileSync(`${root}/results/story.json`, `${JSON.stringify({ about, results })}\n`);
