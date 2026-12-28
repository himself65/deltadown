// Runs the built package with other versions of Marked, each in a directory of its own.
// Usage: node test/versions.ts [newest | version...], by default every published 18.x
import assert from 'node:assert/strict';
import { execFile, execFileSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { availableParallelism, tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { promisify } from 'node:util';
import { verifiedVersions } from '../src/versions.ts';

const run = promisify(execFile);
const root = resolve(import.meta.dirname, '..');
const modules = resolve(root, '../../node_modules');
// Versions that have to stay on the fast paths. The others only have to be right.
const incremental = new Set(verifiedVersions());
const suites = [
  ['adversarial.ts', '184', '3000'],
  ['table-edges.ts', '184', '3000'],
  ['list-edges.ts', '184', '3000'],
  ['paragraph-edges.ts', '184', '3000'],
  ['span-edges.ts', '184', '3000'],
] as const;

const published = JSON.parse(
  execFileSync('pnpm', ['view', 'marked', 'versions', '--json'], { encoding: 'utf8' }),
) as string[];
const all = published
  .filter((version) => /^18\.\d+\.\d+$/.test(version))
  .sort((a, b) => a.localeCompare(b, 'en', { numeric: true }));
const names = process.argv.slice(2);
const versions = names[0] === 'newest' ? all.slice(-1) : names.length ? names : all;
assert.ok(versions.length);

const temp = mkdtempSync(join(tmpdir(), 'deltadown-marked-'));
async function check(version: string): Promise<string> {
  const home = join(temp, version);
  mkdirSync(join(home, 'node_modules/marked'), { recursive: true });
  mkdirSync(join(home, 'node_modules/deltadown'));
  mkdirSync(join(home, 'test'));
  cpSync(join(root, 'src/versions.ts'), join(home, 'src/versions.ts'));
  writeFileSync(join(home, 'package.json'), '{"type":"module"}');
  const archive = join(home, `marked-${version}.tgz`);
  const response = await fetch(`https://registry.npmjs.org/marked/-/marked-${version}.tgz`);
  assert.ok(response.ok, `npm answered ${String(response.status)} for Marked ${version}`);
  writeFileSync(archive, await response.bytes());
  await run('tar', ['-xzf', archive, '-C', 'node_modules/marked', '--strip-components', '1'], {
    cwd: home,
  });
  for (const path of ['dist', 'package.json'])
    cpSync(join(root, path), join(home, 'node_modules/deltadown', path), { recursive: true });
  for (const name of [
    'marked-cjk-friendly',
    'get-east-asian-width',
    'decode-named-character-reference',
    'character-entities',
  ])
    if (existsSync(join(modules, name)))
      cpSync(join(modules, name), join(home, 'node_modules', name), { recursive: true });
  for (const name of ['version.ts', 'tokens.ts', ...suites.map(([suite]) => suite)])
    cpSync(join(root, 'test', name), join(home, 'test', name));
  const { stdout } = await run('node', ['test/version.ts'], { cwd: home });
  const [mode, fingerprint] = stdout.trim().split(' ');
  const fast = mode === 'incremental';
  if (incremental.has(version)) assert.ok(fast, `Marked ${version} left the fast paths`);
  // Without fast paths there are no edges to look for.
  for (const [suite, seed, rounds] of fast ? suites : suites.slice(0, 1))
    await run('node', [join('test', suite), seed, fast ? rounds : '300'], { cwd: home });
  return `${String(mode)}, fingerprint ${String(fingerprint)}`;
}

const results = new Map<string, string>();
const waiting = versions.slice();
async function work(): Promise<void> {
  for (let version = waiting.shift(); version; version = waiting.shift())
    results.set(version, await check(version));
}
try {
  await Promise.all(Array.from({ length: Math.min(5, availableParallelism()) }, work));
} finally {
  rmSync(temp, { recursive: true, force: true });
}
for (const version of versions) console.log(`Marked ${version}: ${String(results.get(version))}`);
// The scheduled workflow asks for the newest version and has to say when it is slow.
if (process.argv[2] === 'newest')
  assert.ok(
    results.get(String(versions[0]))?.startsWith('incremental'),
    `Marked ${String(versions[0])} gets a complete pass with every write. See RELEASING.md.`,
  );
