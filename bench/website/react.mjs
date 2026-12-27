// How long one update of a chat message takes: from the text so far to the DOM, in Chromium with
// the production build of React. Each library has its own browser and draws some answers first, so
// that its code is warm. Then the libraries take turns. Each update counts with the median of all
// rounds, and the total is that of the round in the middle, with every pause that happened in it.
//
//   node react.mjs [rounds] [characters per update] [text ...]
import { readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { cpus } from 'node:os';
import { chromium } from 'playwright';
import { libraries } from './build.mjs';
import { texts } from './texts.mjs';

const [rounds = 5, step = 24] = process.argv.slice(2, 4).map(Number);
const names = process.argv.length > 4 ? process.argv.slice(4) : Object.keys(texts);
const root = import.meta.dirname;

const quantile = (values, q) => {
  const sorted = values.toSorted((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * q))];
};
const round = (value) => Number(value.toFixed(3));
const sum = (values) => values.reduce((all, value) => all + value, 0);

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
          headers: {
            'cross-origin-opener-policy': 'same-origin',
            'cross-origin-embedder-policy': 'require-corp',
          },
          body: '<!doctype html><main id="message"></main>',
        })
      : route.abort(),
  );
  await page.goto('https://bench.test/');
  await page.addScriptTag({ path: `${root}/dist/${library}.js` });
  return { browser, page };
}

/** One answer from the first character to the last. */
const stream = (page, text) =>
  page.evaluate(
    async ([text, step]) => {
      window.start();
      await new Promise((done) => setTimeout(done, 20));
      const { port1, port2 } = new MessageChannel();
      const times = [];
      for (let end = step; end < text.length + step; end += step) {
        times.push(window.show(text.slice(0, end)));
        // Updates come in tasks of their own. What a library loads late can arrive in between.
        await new Promise((done) => {
          port1.onmessage = done;
          port2.postMessage(null);
        });
      }
      window.start();
      return { times, whole: window.show(text) };
    },
    [text, step],
  );

const pages = {};
for (const library of Object.keys(libraries)) pages[library] = await open(library);
for (const { page } of Object.values(pages))
  for (let i = 0; i < 5; i++) await stream(page, texts.answer.text);

const results = [];
for (const name of names) {
  const { label, text } = texts[name];
  const runs = Object.fromEntries(Object.keys(libraries).map((library) => [library, []]));
  for (let i = 0; i < rounds; i++) {
    const order = Object.keys(libraries);
    for (const library of [...order.slice(i % order.length), ...order.slice(0, i % order.length)])
      runs[library].push(await stream(pages[library].page, text));
  }
  console.log(`\n${label}: ${text.length} characters, ${Math.ceil(text.length / step)} updates`);
  for (const [library, list] of Object.entries(runs)) {
    const times = list[0].times.map((_, i) => quantile(list.map((run) => run.times[i]), 0.5));
    const result = {
      text: name,
      library,
      p50: round(quantile(times, 0.5)),
      p95: round(quantile(times, 0.95)),
      max: round(Math.max(...times)),
      total: round(quantile(list.map((run) => sum(run.times)), 0.5)),
      whole: round(quantile(list.map((run) => run.whole), 0.5)),
      times: times.map(round),
    };
    results.push(result);
    const { times: _, text: __, library: ___, ...shown } = result;
    console.log(' ', libraries[library].padEnd(18), shown);
  }
}
const version = await pages.deltadown.browser.version();
for (const { browser } of Object.values(pages)) await browser.close();

if (names.length === Object.keys(texts).length) {
  const require = createRequire(import.meta.url);
  const { dependencies } = require('./package.json');
  const about = {
    date: new Date().toISOString().slice(0, 10),
    machine: cpus()[0].model,
    chromium: version,
    versions: dependencies,
    rounds,
    step,
    texts: Object.fromEntries(names.map((name) => [name, { label: texts[name].label, characters: texts[name].text.length }])),
    sizes: JSON.parse(readFileSync(`${root}/results/sizes.json`, 'utf8')).react,
  };
  writeFileSync(`${root}/results/react.json`, `${JSON.stringify({ about, results })}\n`);
}
