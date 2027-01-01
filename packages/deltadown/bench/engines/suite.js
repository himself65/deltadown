import * as before from 'engine-base';
import * as after from 'engine-head';
import { Marked } from 'marked';

import { options, raw, web } from './streams.json';

// Synthetic replies from the paired snapshot replay. Preserve empty
// snapshots, speculative closers and the original fragment boundaries.
function replayInputs(streams, method) {
  return streams.map(({ name, edits }) => {
    let source = '';
    const inputs = edits.map(([back, append]) => {
      if (method === 'write') {
        if (back !== 0) throw Error('unexpected edit in append stream');
        return append;
      }
      source = source.slice(0, source.length - back) + append;
      return source;
    });
    return [method + '-' + name, method, inputs];
  });
}

const rows = Array.from({ length: 22 }, (_, i) => '| 地区 ' + i + ' | ' + (100 + i) + '% |');
const list = Array.from({ length: 14 }, (_, i) => '- **指标 ' + (i + 1) + '** 含 tax 与成本');
const table = ['| Area | 比例 |', '| --- | ---: |', ...rows].join('\n');
const prose = '预期**改善**，follow-up 仍需确认。数据为 ~5，详见 https://example.org。';
const cite = '<reference title="Example" url="https://example.org">';
const closed = '</reference>';
const quote = '引文 **不加粗**，across chunks';
const lead = '观察 <stock>ABC</stock> ' + cite;
const tasks = Array.from({ length: 24 }, (_, i) => '- [ ] 第 ' + (i + 1) + ' 周，确认 **设备** 含税价格。');
const labeledTasks = Array.from(
  { length: 24 },
  (_, i) => '- [ ] **第 ' + (i + 1) + ' 周**，确认 设备 含税价格。',
);
const longText = '**观察** ' + '这里需要注意的是，订单增加的速度仍然比此前更快。'.repeat(180);
function snapshots(text, size) {
  const inputs = [];
  let input = '';
  for (let i = 0; i < text.length; i += size) {
    input += text.slice(i, i + size);
    inputs.push(input);
  }
  return inputs;
}
const cuts = (text) => text.match(/[\s\S]{1,8}/g);
const edits = [
  lead + closed,
  ...Array.from(quote, (_, i) => lead + quote.slice(0, i + 1) + closed),
];
const deck = [
  ...replayInputs(raw, 'write'),
  ...replayInputs(web, 'update'),
  [
    'mixed',
    'write',
    cuts(
      [prose.repeat(5), lead + quote + closed, '`<stock>raw</stock>`', lead + '未闭合'].join(
        '\n\n',
      ),
    ),
  ],
  [
    'lists',
    'write',
    [list[0], ...list.slice(1).flatMap((s) => ['\n' + s.slice(0, 5), s.slice(5, 9), s.slice(9)])],
  ],
  ['table', 'write', [...cuts(table.slice(0, -1)), '|\n\n#', ' 总结', '\n\n1. **A', '** 示例']],
  [
    'edits',
    'update',
    [...edits, ...['A', 'AB', 'ABC', 'ABC 中文'].map((s) => table + '\n\n1. **' + s + '**')],
  ],
  ['formatted-tasks', 'update', snapshots(tasks.join('\n'), 16)],
  ['labeled-tasks', 'update', snapshots(labeledTasks.join('\n'), 16)],
  ['long-snapshots', 'update', snapshots(longText, 24)],
  ['prose', 'write', cuts('**消息** 这是中英文段落的内容与一些变化，包含许多细节'.repeat(32))],
];

function same(a, b) {
  if (Object.is(a, b)) return true;
  if (
    !a ||
    !b ||
    typeof a !== 'object' ||
    typeof b !== 'object' ||
    Array.isArray(a) !== Array.isArray(b) ||
    (Array.isArray(a) && a.length !== b.length)
  )
    return false;
  const keys = Object.keys(a);
  return (
    keys.length === Object.keys(b).length &&
    keys.every((k) => Object.prototype.hasOwnProperty.call(b, k) && same(a[k], b[k]))
  );
}

function verify(lib, name, method, inputs) {
  const full = new Marked(lib.createMarkdownExtension(options));
  const stream = lib.createIncrementalLexer(options);
  if (!stream.incremental) throw Error('inactive fast paths');
  const renderer = new Marked(lib.createIncrementalLexer(options).extension);
  const saved = [];
  let source = '';
  for (const input of inputs) {
    source = method === 'write' ? source + input : input;
    const got = stream[method](input);
    const expected = full.lexer(source);
    if (!same(got, expected) || renderer.parse(source) !== full.parse(source))
      throw Error('prefix ' + name + ' #' + saved.length);
    saved.push([got, expected]);
  }
  const { lexUnits, inlineUnits, tableUnits, fallback } = stream.stats;
  stream.reset();
  if (!saved.every(([got, expected]) => same(got, expected))) throw Error('history ' + name);
  return { count: inputs.length, lexUnits, inlineUnits, tableUnits, fallback };
}

// Use work to catch regressions deterministically, even on coarse browser clocks.
function checkBudget() {
  for (const [start, delta, units] of [
    ['- **摘要** 说明', '\n- **风险', 6],
    [table.slice(0, -1), '|\n\n#', 1],
  ]) {
    const stream = after.createIncrementalLexer(options);
    stream.write(start);
    const first = stream.stats.lexUnits;
    stream.write(delta);
    if (stream.stats.lexUnits - first > units) throw Error('repeated block work on ' + delta);
  }
  const stream = after.createIncrementalLexer(options);
  for (const items of [tasks, labeledTasks]) {
    const settled = stream.write(items.join('\n'))[0];
    const units = stream.stats.lexUnits;
    const continued = stream.write(' Done')[0];
    if (
      continued.items[0] !== settled.items[0] ||
      stream.stats.lexUnits - units > items[items.length - 1].length + 5
    )
      throw Error('repeated work on completed tasks');
    stream.reset();
  }
  const prefix = table + '\n\n1. **';
  const prev = stream.update(prefix + 'A**');
  if (stream.update(prefix + 'AI**')[0] !== prev[0]) throw Error('lost settled table');
  stream.reset();
  const start = 'Intro.\n\n- **First** item\n';
  const old = stream.update(start + '- **Se**');
  const line = '- **Second** item';
  const initialUnits = stream.stats.lexUnits;
  const edited = stream.update(start + line);
  if (edited[2].items[0] !== old[2].items[0] || stream.stats.lexUnits - initialUnits !== line.length)
    throw Error('repeated work on a last-item edit');

  const full = new Marked(after.createMarkdownExtension(options));
  stream.reset();
  const gap = 'Intro.\n\n';
  const prior = stream.update(gap + '**交**');
  const work = stream.stats;
  const label = '**交付**';
  const revised = stream.update(gap + label);
  if (
    revised[0] !== prior[0] ||
    stream.stats.writes !== work.writes + 1 ||
    stream.stats.lexUnits - work.lexUnits > label.length ||
    !same(prior, full.lexer(gap + '**交**')) ||
    !same(revised, full.lexer(gap + label))
  )
    throw Error('incorrect or repeated work on a revised bold label');

  stream.reset();
  const header = '| Area | 比例 |';
  const pipe = stream.write('|');
  const preview = stream.write(header.slice(1));
  if (stream.stats.lexCalls !== 0) throw Error('premature block lex on a pipe header');
  const delimiter = '\n| --- | ---: |';
  const parsed = stream.write(delimiter);
  if (
    parsed[0]?.type !== 'table' ||
    stream.stats.lexCalls !== 1 ||
    stream.stats.lexUnits !== header.length + delimiter.length ||
    !same(pipe, full.lexer('|')) ||
    !same(preview, full.lexer(header)) ||
    !same(parsed, full.lexer(header + delimiter))
  )
    throw Error('incorrect table handoff from a provisional pipe header');

  // A partial closer can change which opening star it pairs with.
  // Check the intermediate tokens again after the final write.
  for (const parts of [
    ['看**消', '息', '**。'],
    ['- **价格** 确认', '\n- **时', '间*', '* 明天'],
  ]) {
    stream.reset();
    let source = '';
    const saved = [];
    for (const part of parts) {
      source += part;
      saved.push([stream.write(part), full.lexer(source)]);
    }
    if (stream.stats.inlineCalls || saved.some(([tokens, expected]) => !same(tokens, expected)))
      throw Error('incorrect or repeated inline work on a split label');
  }

  stream.reset();
  const link = '约 ~5 详见 https://example.org。';
  const cited = stream.write(link);
  const seen = stream.stats.inlineCalls;
  const more = stream.write('下一条');
  if (
    cited[0].tokens[1].type !== 'link' ||
    more[0].tokens[1] !== cited[0].tokens[1] ||
    stream.stats.inlineCalls !== seen ||
    !same(cited, full.lexer(link)) ||
    !same(more, full.lexer(link + '下一条'))
  )
    throw Error('repeated URL after a configured punctuation boundary');

  stream.reset();
  const empty = stream.update(lead + closed);
  const filled = stream.update(lead + quote + closed);
  if (
    empty[0].tokens[1].type !== 'tag' ||
    filled[0].tokens[1] !== empty[0].tokens[1] ||
    stream.stats.writes !== 2 ||
    !same(empty, full.lexer(lead + closed)) ||
    !same(filled, full.lexer(lead + quote + closed))
  )
    throw Error('lost a closed tag before a revised body');
}

const now = globalThis.__now || (() => performance.now());
let sink = 0;
function timed(lib, method, inputs, repeats) {
  const t0 = now();
  for (let n = 0; n < repeats; n++) {
    const stream = lib.createIncrementalLexer(options);
    for (const input of inputs) sink += stream[method](input).length;
  }
  return (now() - t0) / repeats;
}
// Keep timer calls and sorting out of the throughput pairs. Browser
// precision varies by context, so report per-write tails on hosts only.
function tails(lib, method, inputs, batch) {
  const samples = [];
  for (let n = 0; n < batch; n++) {
    const stream = lib.createIncrementalLexer(options);
    for (const input of inputs) {
      const start = now();
      const tokens = stream[method](input);
      const end = now();
      sink += tokens.length;
      samples.push((end - start) * 1000);
    }
  }
  samples.sort((a, b) => a - b);
  return [0.95, 0.99].map((q) => samples[Math.ceil(q * samples.length) - 1]);
}
const result = {};
for (const [name, method, inputs] of deck) {
  const head = verify(after, name, method, inputs);
  let base;
  try {
    base = verify(before, name, method, inputs);
  } catch (error) {
    // A grammar upgrade or a bug fix can invalidate the old implementation.
    // Never time a fallback or an incorrect implementation as a peer.
    result[name] = { head, incompatible: String(error) };
    continue;
  }
  const runs = [];
  function pair(i, n) {
    if (i % 4 === 0 || i % 4 === 3)
      return [timed(before, method, inputs, n), timed(after, method, inputs, n)];
    const candidate = timed(after, method, inputs, n);
    return [timed(before, method, inputs, n), candidate];
  }
  // Warm both revisions equally, including calibration. Early calls can
  // take much longer than steady state, especially on the first case.
  for (let i = 0; i < 4; i++) pair(i, 4);
  let batch = 4;
  for (let i = 0; i < 4; i++) {
    const [a, b] = pair(i, batch);
    // Aim for 100 ms even on the faster arm with a coarse browser clock.
    const faster = Math.max(0.01, Math.min(a, b));
    batch = Math.min(2048, Math.max(2, Math.ceil(100 / faster)));
  }
  for (let i = 0; i < 12; i++) runs.push(pair(i, batch));
  const tail = [];
  if (typeof document === 'undefined') {
    const count = Math.ceil(1000 / inputs.length);
    for (let i = 0; i < 8; i++) {
      if (i % 4 === 0 || i % 4 === 3)
        tail.push([tails(before, method, inputs, count), tails(after, method, inputs, count)]);
      else {
        const b = tails(after, method, inputs, count);
        tail.push([tails(before, method, inputs, count), b]);
      }
    }
  }
  const allocated = [];
  if (globalThis.__allocated) {
    const bytes = (lib) => {
      const start = globalThis.__allocated();
      timed(lib, method, inputs, 10);
      return (globalThis.__allocated() - start) / 10;
    };
    for (let i = 0; i < 12; i++) {
      if (i % 4 === 0 || i % 4 === 3) allocated.push([bytes(before), bytes(after)]);
      else {
        const b = bytes(after);
        allocated.push([bytes(before), b]);
      }
    }
  }
  result[name] = { base, head, batch, runs, tail, allocated };
}
// Keep the head-only work checks outside the warmup for both arms.
checkBudget();
globalThis.__report = JSON.stringify({ result, sink });
