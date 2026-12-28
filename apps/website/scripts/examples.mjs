// Runs the samples of the documentation. A sample that is followed by a block with the title
// "Output" (or "输出") must print exactly that. TypeScript checks the same samples while the site
// is built.
//
//   pnpm run examples [part of a path]
import { readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { format } from 'node:util';
import { createJiti } from 'jiti';

const root = join(import.meta.dirname, '..');
const content = join(root, 'content/docs');
const only = process.argv[2] ?? '';
const files = readdirSync(content, { recursive: true }).filter((file) => file.endsWith('.mdx') && file.includes(only));

const print = console.log;
let lines = [];
console.log = (...values) => lines.push(format(...values));

let ran = 0;
let checked = 0;
let failed = 0;
for (const file of files.sort()) {
  const blocks = [];
  // Code in a list or a tab is indented.
  for (const [, indent, info, body] of readFileSync(join(content, file), 'utf8').matchAll(/^( *)```(\S[^\n]*)\n([\s\S]*?)^\1```$/gm))
    blocks.push({ info, body: body.replace(new RegExp(`^${indent}`, 'gm'), '') });
  for (const [i, { info, body }] of blocks.entries()) {
    const [, language] = /^(tsx?) twoslash\b/.exec(info) ?? [];
    if (!language || info.includes('norun')) continue;
    // Node.js cannot import CSS.
    const code = body.replace(/^import '[^']+\.css';$/gm, '').replace(/^\s*\/\/\s*(?:---cut.*|\^\?.*|@\w+.*)$/gm, '');
    // The sample is written next to node_modules, where its imports are found.
    const path = join(root, `.example-${process.pid}-${ran}.${language}`);
    writeFileSync(path, code);
    lines = [];
    try {
      const jiti = createJiti(path, { fsCache: false, moduleCache: false, jsx: { runtime: 'automatic' } });
      await jiti.import(path);
      ran++;
      const next = blocks[i + 1];
      if (next && /title="(Output|输出)"/.test(next.info)) {
        checked++;
        const [got, wanted] = [lines.join('\n').trim(), next.body.trim()];
        if (got !== wanted) throw new Error(`printed\n${got}\n\nbut the page says\n${wanted}`);
      }
    } catch (error) {
      failed++;
      print(`\n${file}, sample ${i + 1}\n${code.trim()}\n\n${error.stack ?? error}`);
    } finally {
      rmSync(path, { force: true });
    }
  }
}
print(`${ran} samples ran, ${checked} outputs compared, ${failed} failed`);
if (failed) process.exit(1);
