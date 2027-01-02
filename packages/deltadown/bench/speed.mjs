// Compares the speed of this checkout with an earlier commit, for CI. Each version has processes of
// its own, which take turns: in one process they change how the engine compiles each other.
//
//   node bench/speed.mjs [base commit] [rounds]
import { execFileSync } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { build } from 'vite';

/** A case fails when it is this much slower, and slower in three of four rounds. */
const limit = 1.2;

const dir = import.meta.dirname;
const root = resolve(dir, '../../..');
const [ref = 'HEAD', rounds = 7] = process.argv.slice(2);
const git = (...args) => execFileSync('git', args, { cwd: root });
const sha = git('rev-parse', '--verify', '--end-of-options', `${ref}^{commit}`).toString().trim();
mkdirSync(join(dir, '.cache'), { recursive: true });
const work = mkdtempSync(join(dir, '.cache/speed-'));

/** One file with the cases and the library from `folder`. */
async function bundle(name, folder) {
  // The version of Node.js has the fast paths from the start. Older commits have only `index`.
  const entry = (path) =>
    [join(path, 'eager.ts'), join(path, 'index.ts')].find((file) => existsSync(file));
  const [{ output }] = await build({
    configFile: false,
    logLevel: 'error',
    resolve: {
      conditions: ['module', 'import', 'default'],
      alias: { 'the-lexer': entry(folder), 'the-view': entry(join(folder, 'view')) },
    },
    build: {
      write: false,
      minify: false,
      target: 'es2022',
      lib: { entry: join(dir, 'speed-cases.js'), formats: ['es'] },
    },
  });
  const file = join(work, `${name}.mjs`);
  writeFileSync(file, output[0].code);
  return file;
}

const median = (values) => values.toSorted((a, b) => a - b)[values.length >> 1];

try {
  execFileSync('tar', ['-xf', '-'], {
    cwd: work,
    input: git('archive', `${sha}:packages/deltadown`, 'src'),
  });
  // A base from before an update of Marked does not know the installed version, and would read the
  // complete text with every write. Compare its fast paths, which only have to be fast here.
  const versions = join(work, 'src/versions.ts');
  if (existsSync(versions)) {
    const source = readFileSync(versions, 'utf8');
    const known = source.replace('verified.has(markedFingerprint())', 'true');
    if (known === source) throw new Error('The check of the version is not in versions.ts');
    writeFileSync(versions, known);
  }
  const files = [await bundle('base', join(work, 'src')), await bundle('head', join(dir, '../src'))];
  const run = (file) => JSON.parse(execFileSync(process.execPath, [file], { encoding: 'utf8' }));
  const pairs = [];
  const measure = (count) => {
    for (let i = 0; i < count; i++) {
      const order = i % 2 ? [1, 0] : [0, 1];
      const pair = [];
      for (const arm of order) pair[arm] = run(files[arm]);
      pairs.push(pair);
    }
  };
  const compare = (name) => {
    const times = pairs.map(([base, head]) => [base[name], head[name]]);
    const change = median(times.map(([base, head]) => head / base));
    const lost = times.filter(([base, head]) => head > base).length;
    return { times, change, lost, slower: change > limit && lost >= 0.75 * times.length };
  };
  measure(rounds);
  const names = Object.keys(pairs[0][1]);
  // In few rounds, one of this many cases often looks slower by chance. Then more rounds decide.
  if (names.some((name) => compare(name).slower)) measure(3 * rounds);

  const lines = [
    `### Speed against ${sha.slice(0, 10)}`,
    '',
    'Milliseconds for one whole text in steps of 24 characters.',
    '',
    '| Case | Base | Head | Change | Slower in |',
    '| --- | ---: | ---: | ---: | ---: |',
  ];
  const slow = names.filter((name) => compare(name).slower);
  for (const name of names) {
    const { times, change, lost } = compare(name);
    const [base, head] = [0, 1].map((arm) => median(times.map((pair) => pair[arm])).toFixed(3));
    const percent = `${change > 1 ? '+' : ''}${((change - 1) * 100).toFixed(1)}%`;
    lines.push(`| ${name} | ${base} | ${head} | ${percent} | ${lost}/${times.length} |`);
  }
  console.log(lines.join('\n'));
  if (process.env.GITHUB_STEP_SUMMARY)
    appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${lines.join('\n')}\n`);
  if (slow.length) {
    console.error(`::error::More than ${Math.round((limit - 1) * 100)}% slower: ${slow.join(', ')}`);
    process.exitCode = 1;
  }
} finally {
  rmSync(work, { force: true, recursive: true });
}
