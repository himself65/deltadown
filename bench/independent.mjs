// Run from the project root after npm run bench:setup.
// node bench/independent.mjs [--check]   (--check stops before timing)
import assert from 'node:assert/strict';
import { cpus } from 'node:os';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { create } from './baselines/vecto-main.mjs';

// Fixed, hand-authored synthetic replies. No source from the development fixtures.
const docs = {
  troubleshooting: [
    '## Why the test passes locally',
    'The log shows a **date boundary**, even though the two instants are only a second apart. Check whether the test runner uses the same clock as your shell. The machine can have a different *default zone* in a child process.',
    '1. Print `date.toISOString()` on both sides.\n2. Compare the formatted date in UTC.\n3. Keep the original input for one more run.',
    'A small reproduction\n--------------------',
    '```js\nconst at = new Date("2030-03-10T00:15:00Z")\nfor (const timeZone of ["UTC", "America/Los_Angeles"]) {\n  console.log(at.toLocaleDateString("en-CA", { timeZone }))\n}\n```',
    'The output can refer to **different dates**. Formatting discards information. If the value represents a calendar day, store the date without attaching a local time.',
    '> A fixed offset can mask the bug during part of the year.\n> Keep the name of the zone when you mean local time.',
    '### What to change',
    '- [x] Remove the ~~midnight~~ assumption.\n- [ ] Exercise both transitions in the [test plan](/guides/time-zones).\n- [ ] Recheck the exported CSV with the same data.',
    'I would keep the first failing example in the suite. It will help if the formatter changes again.',
  ],
  workshop: [
    '# 修复一本旧相册 📔',
    '先观察装订方式。如果书脊能自然摊开，就从**中间那一页**开始记录。拍一张照片，再把松动的纸页按原有顺序排好。每张纸的背面也要检查，可能藏着铅笔写的日期。',
    '## 工具清单',
    '| 工具 | 数量 | 备注 |\n| :-- | --: | --- |\n| 软毛刷 | 1 | 刷去浮尘 |\n| 无酸纸 | 6 | 裁成 `12 × 18 cm` |\n| 纸夹 | 2 | 先垫一小片纸 |',
    '把照片和说明卡分开摆放。对照[编号示意图](/album/labels?lang=zh)检查每组的页码，再把方向写在临时标签上。',
    '> **注意**\n>\n> 不要直接在照片上写字。相片表面如果已经粘在一起，先停下来。',
    '## 这样记录每一页',
    '1. 确认页码。\n   - 正面用 A 表示。\n   - 反面用 B 表示。\n2. 在卡片上写下地点和大概年份。\n3. 留一行空白，以后补上名字。',
    '举个例子，`p03-A` 可以对应 *夏末的花园*。不确定的年份用问号标识，把 ~~1988~~ 改成 “1988 年左右”。',
    '---',
    '最后把照片数量写在封底的索引上。下次翻阅时，从索引就能找到需要的那张照片。',
  ],
  menu: [
    '## A dinner for six',
    'Start with the bread. The dough can rest while you prepare the vegetables, and the oven will already be hot when the carrots go in. I would serve the dressing **on the side** so the greens keep their crunch.',
    '### Timeline',
    '| Minutes left | Task |\n| ---: | --- |\n| 75 | Mix the dough |\n| 50 | Slice the carrots |\n| 30 | Roast *both* trays |\n| 10 | Toast the seeds |',
    'While the trays are in the oven, make a quick dressing with lemon juice, a little mustard and olive oil. For a milder flavour, grate half an apple into the bowl and let it settle for five minutes.',
    '- **More texture** — add sunflower seeds or chopped almonds.\n- **More colour** — fold in the leaves at the very end.\n- **For tomorrow** — save half a tray in a shallow container.',
    '## Serving the bread',
    'Slice it into twelve pieces and stack them in two baskets. You can keep one basket warm under a tea towel while the first one goes around. See [the folding diagram](/recipes/fold#thirds) for a way to make smaller rolls.',
    '![A plate with greens and a bread roll](/images/menu.png "Serving idea")',
    '> If the bread finishes early, lay it on a rack for a few minutes. Wrapping it immediately can soften the crust.',
    'Give each guest a small jug of dressing. There is no need to toss the whole salad at once.',
  ],
  journal: [
    '# A night under the stars',
    'Use the [sky chart][chart] to find the long arc from the handle of the Big Dipper. The first bright star on the extension is **Arcturus**. Trace the arc a little farther and look for *Spica*.',
    '## Before the lights go out',
    '- Copy the local sunset time into your notebook.\n- Mark the western horizon with a pencil.\n- Leave a space beside each sketch for a second observation.',
    'Your first sketch can be rough. Pick a tree or a chimney as a reference. Keep the edge of the roof in view each time you look up. It gives you a way to compare the **apparent motion** without a tripod.',
    '> Take a break after the first drawing.\n> Come back half an hour later and stand on the same paving stone.',
    'A sample entry\n==============',
    '~~~text\n21:00   Above the left branch\n21:35   Directly over the chimney\n22:00   Level with the top window\n~~~',
    'Why did the angle change? Earth turns as you watch, so the stars appear to drift westward. Try [a second chart][chart] for the next month and compare the positions at the same hour.',
    'Keep the page open for a final note about haze, cloud cover or light from nearby windows. Those details can explain a faint star that disappears between drawings.',
    '[chart]: https://example.org/sky "Printable map"',
  ],
};
const seed = 98317;
const targets = [16, 80, 192];
const seeds = [seed, seed + 1, seed + 2];
const warmups = 6;
const rounds = 16;
const batch = 4;
let sink = 0;

function split(s, target, state) {
  const chunks = [];
  for (let offset = 0; offset < s.length;) {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    const n = Math.floor((state / 2 ** 32) * (target + 1)) + target / 2;
    chunks.push(s.slice(offset, offset + n));
    offset += n;
  }
  return chunks;
}

function verify(chunks) {
  let text = '';
  const ours = createIncrementalLexer();
  const theirs = create();
  let degraded = 0;
  for (const chunk of chunks) {
    text += chunk;
    const expected = marked.lexer(text);
    assert.deepStrictEqual(ours.write(chunk), expected);
    assert.deepStrictEqual(theirs.write(chunk), expected);
    if (theirs.degradedReason) degraded++;
  }
  assert.deepStrictEqual(ours.end(), theirs.end());
  return { writes: chunks.length, fallback: ours.stats.fallback, degraded };
}

function timed(make, chunks) {
  const streams = Array.from({ length: batch }, () => make());
  const start = performance.now();
  for (const stream of streams) {
    for (const chunk of chunks) sink += stream.write(chunk).length;
  }
  return (performance.now() - start) / batch;
}

function paired(chunks, seed) {
  const ratios = [];
  const ms = [];
  for (let r = -warmups; r < rounds; r++) {
    const reverse = (seed + r) % 2;
    const pair = reverse ? [create, createIncrementalLexer] : [createIncrementalLexer, create];
    const times = pair.map((make) => timed(make, chunks));
    if (r < 0) continue;
    if (reverse) times.reverse();
    ratios.push(times[1] / times[0]);
    ms.push(times);
  }
  return { ratios, ms };
}

function median(values) {
  const x = values.toSorted((a, b) => a - b);
  return (x[x.length / 2 - 1] + x[x.length / 2]) / 2;
}

const checkOnly = process.argv.includes('--check');
const rows = [];
const summary = [];
for (const [doc, blocks] of Object.entries(docs)) {
  const src = blocks.join('\n\n');
  for (const target of targets) {
    const ratios = [];
    for (const seed of seeds) {
      const chunks = split(src, target, seed);
      const counts = verify(chunks);
      const row = { doc, target, seed, ...counts };
      if (!checkOnly) {
        const pair = paired(chunks, seed);
        ratios.push(...pair.ratios);
        row.ms = pair.ms;
      }
      rows.push(row);
    }
    if (ratios.length) summary.push({ doc, target, paired: median(ratios),
      wins: ratios.filter((x) => x > 1).length, above120: ratios.filter((x) => x > 1.2).length });
  }
}
const info = { node: process.version, cpu: cpus()[0].model, marked: JSON.parse(readFileSync('node_modules/marked/package.json', 'utf8')).version,
  vecto: '571430d', targets, seeds, warmups, rounds, batch, order: ['incremental', 'vecto-main'] };
const prefixes = rows.reduce((s, r) => s + r.writes, 0);
console.log('Independent prefixes verified', prefixes);
if (!checkOnly) {
  mkdirSync('results', { recursive: true });
  const data = { info, prefixes, summary, rows, sink };
  writeFileSync('results/independent.json', JSON.stringify(data, null, 2) + '\n');
  for (const { doc, target, paired, wins, above120 } of summary)
    console.log(doc, target, paired.toFixed(3), wins, above120);
}
