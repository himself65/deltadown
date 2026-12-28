// Checks the links between the pages of the built site: the page exists, the heading exists, and a
// link stays in the language of its page.
//
//   pnpm run build && pnpm run links
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const out = join(import.meta.dirname, '../out');
const pages = readdirSync(out, { recursive: true }).filter((file) => file.endsWith('.html'));
const html = new Map(pages.map((page) => [page, readFileSync(join(out, page), 'utf8')]));
const ids = new Map([...html].map(([page, text]) => [page, new Set([...text.matchAll(/\sid="([^"]+)"/g)].map(([, id]) => id))]));

let checked = 0;
const wrong = new Set();
for (const [page, text] of html) {
  const url = new URL(page.replace(/index\.html$/, ''), 'http://site/');
  const language = /^(en|zh)\//.exec(page)?.[1];
  for (const [tag, href] of text.matchAll(/<a\s[^>]*?href="([^"]*)"[^>]*>/g)) {
    const to = new URL(href.replaceAll('&amp;', '&'), url);
    if (to.origin !== url.origin) continue;
    checked++;
    const path = decodeURIComponent(to.pathname).slice(1);
    const file = path === '' || path.endsWith('/') ? `${path}index.html` : path;
    const id = decodeURIComponent(to.hash.slice(1));
    if (!existsSync(join(out, file))) wrong.add(`${page}: ${href} does not exist`);
    else if (id && !ids.get(file)?.has(id)) wrong.add(`${page}: ${href} has no such heading`);
    // The switch between the languages says which one it leads to.
    else if (language && /^(en|zh)\//.test(path) && !path.startsWith(`${language}/`) && !/\shreflang=/i.test(tag))
      wrong.add(`${page}: ${href} is in the other language`);
  }
}
for (const line of wrong) console.log(line);
console.log(`${pages.length} pages, ${checked} links, ${wrong.size} wrong`);
if (wrong.size) process.exit(1);
