// How often a library takes back text that is already on screen: `**` before the closing marks
// are there, the pipes of a table, the address of a link. Also checks that all libraries end with
// the same text.
//
//   node stays.mjs [characters per update]
import { writeFileSync } from 'node:fs';
import { chromium } from 'playwright';
import { libraries } from './build.mjs';
import { answer } from './texts.mjs';

const step = Number(process.argv[2] ?? 4);
const root = import.meta.dirname;
const text = answer.trimEnd();

const browser = await chromium.launch();
const all = await Promise.all(
  Object.keys(libraries).map(async (library) => {
    const page = await browser.newPage();
    await page.setContent('<!doctype html><main id="message"></main>');
    await page.addScriptTag({ path: `${root}/dist/${library}.js` });
    return page.evaluate(
      async ([text, step]) => {
        // Text of the message. The label of a code block and the buttons are not part of it.
        const extra = '[data-streamdown="code-block-header"], [data-md="bar"], button:not([data-streamdown="link"])';
        const shown = () => {
          const walker = document.createTreeWalker(document.getElementById('message'), NodeFilter.SHOW_TEXT);
          let out = '';
          while (walker.nextNode()) {
            const node = walker.currentNode;
            if (!node.parentElement.closest(extra)) out += node.data.replace(/\s+/g, '');
          }
          return out;
        };
        window.start();
        window.show('```\nload what is loaded late\n```');
        await new Promise((done) => setTimeout(done, 500));
        window.start();
        const takenBack = [];
        let before = '';
        for (let end = step; end < text.length + step; end += step) {
          window.show(text.slice(0, end));
          await new Promise((done) => setTimeout(done));
          const now = shown();
          if (!now.startsWith(before)) {
            let same = 0;
            while (before[same] === now[same]) same++;
            takenBack.push(before.slice(same));
          }
          before = now;
        }
        return { takenBack, final: before };
      },
      [text, step],
    );
  }),
);
await browser.close();

const results = {};
for (const [i, library] of Object.keys(libraries).entries()) {
  const { takenBack, final } = all[i];
  const characters = takenBack.reduce((sum, part) => sum + part.length, 0);
  results[library] = { updates: takenBack.length, characters, sameText: final === all[0].final };
  console.log(libraries[library].padEnd(18), results[library], takenBack.slice(0, 6));
}
const about = { characters: text.length, step, updates: Math.ceil(text.length / step) };
writeFileSync(`${root}/results/stays.json`, `${JSON.stringify({ about, results }, null, 2)}\n`);
