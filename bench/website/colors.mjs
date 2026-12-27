// The time for a block of code with colors, from the first line to the last, in Chromium. Streamdown
// colors in a task of its own, after the update. So this counts all work of the page, from the first
// update until everything is colored, and not only the update itself as `react.mjs` does.
//
//   node colors.mjs [rounds] [characters per update]
import { writeFileSync } from 'node:fs';
import { chromium } from 'playwright';
import { highlighters } from './build.mjs';
import { texts } from './texts.mjs';

const [rounds = 7, step = 24] = process.argv.slice(2).map(Number);
const text = texts.code.text;
const root = import.meta.dirname;
const median = (values) => values.toSorted((a, b) => a - b)[values.length >> 1];

const pages = {};
for (const library of Object.keys(highlighters)) {
  const page = await (await chromium.launch()).newPage();
  await page.setContent('<!doctype html><main id="message"></main>');
  await page.addScriptTag({ path: `${root}/dist/${library}.js` });
  pages[library] = page;
}

/** One block from the first character to the last. */
const stream = (page) =>
  page.evaluate(
    async ([text, step]) => {
      const { port1, port2 } = new MessageChannel();
      const task = () =>
        new Promise((done) => {
          port1.onmessage = done;
          port2.postMessage(null);
        });
      const colored = () => document.querySelectorAll('#message pre span[style*="--"]').length;
      window.start();
      const start = performance.now();
      for (let end = step; end < text.length + step; end += step) {
        window.show(text.slice(0, end));
        await task();
      }
      for (let i = 0; i < 20; i++) await task();
      return { time: performance.now() - start, colored: colored() };
    },
    [text, step],
  );

const runs = Object.fromEntries(Object.keys(pages).map((library) => [library, []]));
// The first rounds load the language and warm the code.
for (let i = 0; i < rounds + 3; i++) {
  for (const [library, page] of Object.entries(pages)) {
    const run = await stream(page);
    if (i > 2) runs[library].push(run);
    else await page.waitForTimeout(200);
  }
}
const results = Object.fromEntries(
  Object.entries(runs).map(([library, list]) => {
    if (list.some((run) => run.colored < 200)) throw new Error(`${library} has no colors`);
    return [library, Number(median(list.map((run) => run.time)).toFixed(1))];
  }),
);
for (const page of Object.values(pages)) await page.context().browser().close();
console.table(results);
writeFileSync(`${root}/results/colors.json`, `${JSON.stringify({ rounds, step, results })}\n`);
