import { execFileSync } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join, resolve } from 'node:path';
import { getHeapStatistics } from 'node:v8';
import { runInThisContext } from 'node:vm';
import { build } from 'vite';

const dir = import.meta.dirname;
const root = resolve(dir, '../../../..');
const [engine = 'node', ref = 'HEAD'] = process.argv.slice(2);
const sha = execFileSync('git', ['rev-parse', '--verify', '--end-of-options', ref + '^{commit}'], {
  cwd: root,
  encoding: 'utf8',
}).trim();
const cache = resolve(dir, '../.cache');
mkdirSync(cache, { recursive: true });
const work = mkdtempSync(join(cache, 'engine-'));

/** Measures the fast paths, not how they load. Older revisions have only `index`. */
function entry(library) {
  const eager = join(library, 'src/eager.ts');
  return existsSync(eager) ? eager : join(library, 'src/index.ts');
}

async function bundle() {
  // Share a single installed peer. Only read the comparison revision's source.
  const archive = execFileSync('git', ['archive', sha + ':packages/deltadown', 'src'], {
    cwd: root,
  });
  execFileSync('tar', ['-xf', '-'], { cwd: work, input: archive });
  const [result] = await build({
    configFile: false,
    logLevel: 'error',
    resolve: {
      alias: {
        'engine-base': entry(work),
        'engine-head': entry(resolve(dir, '../..')),
      },
    },
    build: {
      write: false,
      minify: false,
      target: 'es2020',
      lib: { entry: join(dir, 'suite.js'), name: 'Suite', formats: ['iife'] },
    },
  });
  return result.output[0].code + '\nglobalThis.__report;';
}

async function run(source) {
  if (engine === 'node') {
    if (Number.isFinite(getHeapStatistics().total_allocated_bytes))
      globalThis.__allocated = () => getHeapStatistics().total_allocated_bytes;
    runInThisContext(source);
    return [process.version, globalThis.__report];
  }
  if (engine === 'firefox' || engine === 'webkit' || engine === 'chromium') {
    const pw = createRequire(join(root, 'apps/demo/package.json'))('@playwright/test');
    const browser = await pw[engine].launch();
    try {
      const page = await browser.newPage();
      return [browser.version(), await page.evaluate(source)];
    } finally {
      await browser.close();
    }
  }
  const input = join(work, 'test.js');
  if (engine === 'jsc') {
    const jsc = '/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc';
    writeFileSync(
      input,
      'globalThis.__now = () => preciseTime()*1000;\n' + source + '\nprint(globalThis.__report);',
    );
    return [
      execFileSync('sw_vers', ['-productVersion'], { encoding: 'utf8' }).trim(),
      execFileSync(jsc, [input], { encoding: 'utf8' }),
    ];
  }
  if (engine === 'hermes') {
    const release = '260318099.0.5';
    writeFileSync(input, source);
    return [
      release,
      execFileSync('bash', [join(dir, 'hermes.sh'), release, work, input], {
        encoding: 'utf8',
        stdio: ['ignore', 'pipe', 'inherit'],
      }),
    ];
  }
  throw Error('Use node, firefox, webkit, chromium, jsc or hermes');
}

function median(values) {
  const sorted = values.slice().sort((a, b) => a - b);
  const mid = sorted.length / 2;
  return (sorted[mid - 1] + sorted[mid]) / 2;
}

try {
  const [version, json] = await run(await bundle());
  const { result, sink } = JSON.parse(json);
  const comparable = Object.entries(result).filter(([, item]) => !item.incompatible);
  if (comparable.length && !sink) throw Error('no token output');
  const lines = [
    '### ' + engine + ' ' + version + ' against ' + sha.slice(0, 10),
    '',
    'Warm milliseconds per stream with a shared Marked peer. Timing is diagnostic.',
    '',
    '| Case | Prefixes | Base | Head | Paired change | Head slower | Head recoveries¹ |',
    '| --- | ---: | ---: | ---: | ---: | ---: | ---: |',
  ];
  for (const [name, { incompatible }] of Object.entries(result)) {
    if (incompatible) {
      console.warn('::warning::No comparable base for ' + name);
      lines.push('| ' + name + ' | Head passed | Unavailable | — | — | — | — |');
    }
  }
  for (const [name, { runs, head }] of comparable) {
    if (runs.some((pair) => pair.some((x) => !(x > 0)))) throw Error('timer resolution in ' + name);
    const base = median(runs.map((pair) => pair[0]));
    const next = median(runs.map((pair) => pair[1]));
    const change = 100 * (median(runs.map(([a, b]) => b / a)) - 1);
    const losses = runs.filter(([a, b]) => b > a).length;
    if (change > 10 && losses >= runs.length * 0.75)
      console.warn(
        '::warning::' +
          engine +
          ' ' +
          name +
          ' slower in ' +
          losses +
          ' pairs by a median ' +
          change.toFixed(1) +
          '%',
      );
    lines.push(
      '| ' +
        [
          name,
          head.count,
          base.toFixed(3),
          next.toFixed(3),
          change.toFixed(1) + '%',
          losses + '/' + runs.length,
          head.fallback,
        ].join(' | ') +
        ' |',
    );
  }
  if (comparable.some(([, item]) => item.tail.length)) {
    lines.push(
      '',
      'Per-write microseconds, medians of eight separate samples.',
      '',
      '| Case | Base p95 | Head p95 | Base p99 | Head p99 |',
      '| --- | ---: | ---: | ---: | ---: |',
    );
    for (const [name, { tail }] of comparable) {
      const cell = (arm, i) => median(tail.map((pair) => pair[arm][i])).toFixed(2);
      lines.push('| ' + [name, cell(0, 0), cell(1, 0), cell(0, 1), cell(1, 1)].join(' | ') + ' |');
    }
  }
  if (comparable.some(([, item]) => item.allocated.length)) {
    lines.push(
      '',
      'V8 allocated bytes per replay, including stream creation.',
      '',
      '| Case | Base | Head | Paired change |',
      '| --- | ---: | ---: | ---: |',
    );
    for (const [name, { allocated }] of comparable) {
      const cell = (i) => Math.round(median(allocated.map((pair) => pair[i])));
      const delta = 100 * (median(allocated.map(([a, b]) => b / a)) - 1);
      lines.push('| ' + [name, cell(0), cell(1), delta.toFixed(1) + '%'].join(' | ') + ' |');
    }
  }
  lines.push('', '¹ Counters since the last reset. An edit can reset the stream.', '');
  console.log(lines.join('\n'));
  if (process.env.GITHUB_STEP_SUMMARY)
    appendFileSync(process.env.GITHUB_STEP_SUMMARY, lines.join('\n'));
  if (process.env.ENGINE_OUT)
    writeFileSync(
      process.env.ENGINE_OUT,
      JSON.stringify({ engine, version, sha, result, sink }, null, 2),
    );
} finally {
  rmSync(work, { force: true, recursive: true });
}
