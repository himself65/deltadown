// One cold, isolated V8 heap per input and engine. Run from the package root.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { cpus } from 'node:os';
import { Marked, marked } from 'marked';

const size = 64 * 1024;
const piece = 24;
const writes = Math.ceil(size / piece);
const replayUnits = piece * (writes - 1) * writes / 2 + size;
const sentence = (i) => 'Item ' + i + ' crosses the river just before dawn';
const prose = (i) => sentence(i) + ', and **then** it rests.\n\n';
const inputs = {
  list: ['write', '', (i) => '- ' + sentence(i) + '\n'],
  tasks: ['write', '', (i) => '- [ ] ' + sentence(i) + '\n'],
  'loose tasks': ['write', '', (i) => '- [ ] ' + sentence(i) + '\n\n'],
  links: ['write', '', (i) => '[' + sentence(i) + '](https://example.org/trail/' + i + ')\n'],
  table: ['parse', '|a|b|\n|-|-|\n', (i) => '|' + sentence(i) + '|' + i + '|\n'],
  fence: ['parse', '```js\n', (i) => 'call(' + i + ', "' + sentence(i) + '");\n'],
  'TS then prose': ['write', '```ts\ntype M = { [key: string]: number };\n```\n\n', prose],
  'Python then prose': ['write', '```py\nfor x in xs[1:]:\n    f(x[0])\n```\n\n', prose],
};
function document(name) {
  const [, head, line] = inputs[name];
  let source = head;
  for (let i = 0; ; i++) {
    const row = line(i);
    const remaining = size - source.length - row.length;
    if (remaining < line(i + 1).length) {
      // Fill inside the last label, keeping all lines and destinations complete.
      source += row.replace('Item ', 'Item ' + 'x'.repeat(remaining));
      assert.equal(source.length, size);
      assert.equal(Buffer.byteLength(source), size);
      return source;
    }
    source += row;
  }
}

const hash = (data) => createHash('sha256').update(data).digest('hex');
const digest = (path) => hash(readFileSync(path));
const read = (path) => JSON.parse(readFileSync(path, 'utf8'));
const engines = ['previous', 'current', 'stock'];
const bundles = { previous: 'bench/baselines/.pre-fix/dist/index.js', current: 'dist/eager.js' };
const stock = '../../node_modules/marked/lib/marked.esm.js';
const manifest = Object.keys(inputs).map((name) => ({ name, api: inputs[name][0], sha256: hash(document(name)) }));
const protocol = {
  size, piece, writes, replayUnits, manifest,
  driver: digest(import.meta.filename), previousCommit: 'd8692f469b3d8fd7c40c1645153dc36fb2c92701',
  previous: digest(bundles.previous), current: digest(bundles.current),
  marked: read('../../node_modules/marked/package.json').version, stock: digest(stock),
};
assert.equal(protocol.marked, '18.1.2');
assert.equal(protocol.previous, '4f0ebc4e53d35402258dc689e6b5e58076097f7858871be5ddb311133e84e7ed');
assert.equal(protocol.stock, 'e7b0919876c54c2d9ca6b927db18420a081f6fee8cf1ecfd7cb6ea97a3b55309');

function heap() {
  global.gc();
  global.gc();
  return process.memoryUsage().heapUsed;
}

function run(api, create, chunks, lengths) {
  const stream = create?.();
  const parser = api === 'parse' ? new Marked(...(stream ? [stream.extension] : [])) : undefined;
  let source = '', output;
  const cpu = process.cpuUsage();
  const start = performance.now();
  for (const [i, chunk] of chunks.entries()) {
    if (parser || !stream) source += chunk;
    output = parser ? parser.parse(source) : stream ? stream.write(chunk) : marked.lexer(source);
    lengths[i] = parser ? Buffer.byteLength(output) : output.length;
  }
  const wallMs = performance.now() - start;
  const { user, system } = process.cpuUsage(cpu);
  // Root the final state before returning and discard the loop's stack frame.
  globalThis.live = { stream, parser, source, output };
  return { wallMs, cpuMs: (user + system) / 1000 };
}

function detachedChunks(text) {
  return Array.from({ length: writes }, (_, i) =>
    Buffer.from(text.slice(i * piece, (i + 1) * piece)).toString());
}

async function child(name, engine) {
  const api = inputs[name][0];
  const create = engine === 'stock' ? undefined :
    (await import(new URL('../' + bundles[engine], import.meta.url))).createIncrementalLexer;
  if (engine !== 'stock') assert.equal(typeof create, 'function');
  // Ensure input slices cannot keep a parent string alive and keep the
  // identical input and observation buffers rooted across both GC samples.
  const chunks = detachedChunks(document(name));
  const lengths = new Uint32Array(writes);
  globalThis.inputs = { chunks, lengths };
  const before = heap();
  const timing = run(api, create, chunks, lengths);
  const after = heap();
  const { stream, output, source } = globalThis.live;
  const full = chunks.join('');
  assert.equal(full, document(name));
  if (!stream || api === 'parse') assert.equal(source, full);
  if (api === 'parse') assert.equal(output, marked.parse(full));
  else assert.deepStrictEqual(output, marked.lexer(full));
  if (stream) {
    assert.deepStrictEqual(stream.end(), marked.lexer(full));
    assert.equal(stream.stats.writes, writes);
  }
  assert.ok(lengths.every((n) => n > 0));
  const stats = stream?.stats ?? { lexCalls: writes, lexUnits: replayUnits, full: writes };
  return {
    ...timing, before, after, retained: after - before, stats,
    amplification: stats.lexUnits / size, finalLength: lengths.at(-1), lengths: hash(lengths.join(',')),
    bundle: protocol[engine],
  };
}

function report({ info, rows }) {
  const lines = ['# Retained heap and block lexer work', '',
    '[Method](../bench/retained.md) · [Raw samples and digests](retained.json) · [Driver](../bench/retained.mjs)', '',
    info.node + ' · V8 ' + info.v8 + ' · ' + info.cpu + ' · Marked ' + protocol.marked + '. ' +
    'Each stream receives 65,536 ASCII bytes in ' + writes + ' updates. The three engines agreed on every output length and on the complete final output.', '',
    'Each triple shows **before the fix (d8692f4) / current / stock Marked**. ' +
    'Retained heap is the change in live JS heap after forced GC, in MiB. ' +
    'Work counts UTF-16 units supplied to the block lexer, divided by document length. ' +
    'Times are single cold stream totals in milliseconds. Small differences can reflect startup and host load.', '',
    '| Input | API | Retained MiB | Block input × | Wall ms | CPU ms |',
    '| --- | --- | ---: | ---: | ---: | ---: |'];
  for (const { name, api, samples } of rows) {
    const triple = (key, scale = 1) => engines.map((e) => (samples[e][key] / scale).toFixed(key === 'amplification' ? 4 : 2)).join(' / ');
    lines.push('| ' + [name, api, triple('retained', 2 ** 20), triple('amplification'),
      triple('wallMs'), triple('cpuMs')].join(' | ') + ' |');
  }
  lines.push('', '## Work by incremental build', '',
    'Pairs show **before the fix / current**. Stock Marked receives ' + replayUnits +
    ' units in ' + writes + ' full block calls for each stream. The recovery counter covers reference recovery only.', '',
    '| Input | Block units | Block calls | Full calls | Recoveries |',
    '| --- | ---: | ---: | ---: | ---: |');
  for (const { name, samples } of rows) {
    const pair = (key) => [samples.previous.stats[key], samples.current.stats[key]].join(' / ');
    lines.push('| ' + [name, pair('lexUnits'), pair('lexCalls'), pair('full'), pair('fallback')].join(' | ') + ' |');
  }
  lines.push('', 'The length check covers top-level token counts or HTML byte counts. ' +
    'Full token and HTML comparisons run at the final prefix. Block counters exclude inline work, ' +
    'scanning and rendering. The two parse cases also time HTML creation and consumption.', '');
  return lines.join('\n');
}

const [mode, name, engine] = process.argv.slice(2);
if (mode === '--child') {
  assert.ok(engines.includes(engine) && Object.hasOwn(inputs, name));
  console.log(JSON.stringify(await child(name, engine)));
} else {
  assert.ok(!mode || mode === '--report');
  const file = 'results/retained.json';
  const replay = mode === '--report';
  const saved = replay ? read(file) : null;
  if (replay) {
    assert.deepEqual(saved.protocol, protocol);
    assert.equal(saved.rows.length, manifest.length);
  }
  const rows = manifest.map(({ name, api }, index) => {
    const samples = {};
    for (const e of engines) {
      if (!replay) console.log(name, api, e);
      const sample = replay ? saved.rows[index].samples[e] : JSON.parse(execFileSync(
        process.execPath, ['--expose-gc', import.meta.filename, '--child', name, e], { encoding: 'utf8' }));
      assert.equal(sample.bundle, protocol[e]);
      assert.equal(sample.retained, sample.after - sample.before);
      assert.equal(sample.amplification, sample.stats.lexUnits / size);
      assert.ok(sample.wallMs > 0 && sample.cpuMs >= 0 && sample.finalLength > 0);
      samples[e] = sample;
    }
    for (const e of ['previous', 'current']) {
      assert.equal(samples[e].lengths, samples.stock.lengths, name + ': intermediate length mismatch');
      assert.equal(samples[e].finalLength, samples.stock.finalLength);
    }
    const row = { name, api, samples };
    if (replay) assert.deepEqual(row, saved.rows[index]);
    return row;
  });
  const info = saved?.info ?? { node: process.version, v8: process.versions.v8,
    cpu: cpus()[0].model, platform: process.platform, arch: process.arch };
  const result = { info, protocol, rows };
  mkdirSync('results', { recursive: true });
  if (!replay) writeFileSync(file, JSON.stringify(result, null, 2) + '\n');
  writeFileSync('results/retained.md', report(result));
}
