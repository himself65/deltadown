// Packs every package, checks the archives outside the repository and can keep them for a release.
// Usage: node scripts/pack.mjs [output-directory] [--release]
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import {
  constants,
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, join, resolve } from 'node:path';
import { parseArgs } from 'node:util';
import { packages, unpublished } from './unpublished.mjs';

const root = resolve(import.meta.dirname, '..');
const installed = join(root, 'node_modules');
const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: { release: { type: 'boolean', default: false } },
});
const [output, ...extra] = positionals;
assert(!extra.length, 'Usage: node scripts/pack.mjs [output-directory] [--release]');

const bundled = new Set(['@deltadown/svelte', '@deltadown/react-native']);
const versions = new Map(packages.map(({ manifest }) => [manifest.name, manifest.version]));

const temp = mkdtempSync(join(tmpdir(), 'deltadown-packages-'));
try {
  const modules = join(temp, 'node_modules');
  const entries = [];
  for (const { directory, manifest } of packages) {
    const { name, version, exports } = manifest;
    assert(!manifest.private, `${name} is private`);
    const packed = JSON.parse(
      execFileSync(
        'pnpm',
        ['pack', '--json', '--config.ignore-scripts=true', '--pack-destination', temp],
        { cwd: directory, encoding: 'utf8' },
      ),
    );
    const { files } = packed;
    const filename = basename(packed.filename);
    const paths = files.map((file) => file.path);
    for (const path of ['LICENSE', 'README.md', 'package.json']) assert(paths.includes(path), path);
    for (const path of paths)
      assert.match(
        path,
        /^(LICENSE|README\.md|package\.json|dist\/.+\.(js|d\.ts|css|svelte|d\.svelte\.ts))$/,
        name,
      );

    const target = join(modules, name);
    mkdirSync(target, { recursive: true });
    execFileSync('tar', ['-xzf', join(temp, filename), '--strip-components', '1', '-C', target]);
    // The archive names a version where the repository has `workspace:`.
    const { dependencies = {}, peerDependencies = {} } = JSON.parse(
      readFileSync(join(target, 'package.json'), 'utf8'),
    );
    const needs = { ...dependencies, ...peerDependencies };
    for (const [other, range] of Object.entries(needs))
      if (versions.has(other)) assert.equal(range, versions.get(other), `${name} needs ${other}`);
    // Only what a package declares can be found from the archive.
    for (const other of Object.keys(needs)) {
      const link = join(modules, other);
      if (versions.has(other) || existsSync(link)) continue;
      mkdirSync(dirname(link), { recursive: true });
      symlinkSync(join(installed, other), link, 'dir');
    }
    for (const [path, conditions] of Object.entries(exports)) {
      for (const file of Object.values(conditions)) assert(existsSync(join(target, file)), file);
      entries.push({ name, path: join(name, path), css: path.endsWith('.css') });
    }
    manifest.filename = filename;
    console.log(`${name} ${version}: ${files.length} files`);
  }

  symlinkSync(join(installed, '@angular/compiler'), join(modules, '@angular/compiler'), 'dir');
  writeFileSync(join(temp, 'package.json'), '{"type":"module","private":true}');
  const compilerOptions = {
    strict: true,
    noEmit: true,
    skipLibCheck: true,
    module: 'Preserve',
    target: 'ES2022',
    types: [],
  };
  writeFileSync(
    join(temp, 'tsconfig.json'),
    JSON.stringify({ compilerOptions, files: ['types.ts'] }),
  );
  writeFileSync(
    join(temp, 'types.ts'),
    entries
      .map(({ path, css }, i) =>
        css ? `import '${path}';` : `import * as e${i} from '${path}';\nvoid e${i};`,
      )
      .join('\n'),
  );
  writeFileSync(
    join(temp, 'run.js'),
    // Angular's published format needs its compiler. Only a bundler can read a `.svelte` file, or
    // React Native itself.
    `import '@angular/compiler';\n${entries
      .filter(({ name, css }) => !css && !bundled.has(name))
      .map(
        ({ path }) => `if (!Object.keys(await import('${path}')).length) throw Error('${path}');`,
      )
      .join('\n')}`,
  );
  const run = (...args) =>
    execFileSync(process.execPath, args, { cwd: temp, stdio: 'inherit', env: process.env });
  run(join(installed, 'typescript/bin/tsc'));
  run('run.js');

  if (output) {
    const { release } = values;
    const kept = release ? await unpublished() : packages;
    assert(kept.length, 'npm has all these versions already');
    for (const [i, { manifest }] of kept.entries()) {
      const { version, filename } = manifest;
      // The number keeps the order. The folder is the dist-tag.
      const to = release
        ? join(output, version.includes('-') ? 'next' : 'latest', `${i + 1}-${filename}`)
        : join(output, filename);
      mkdirSync(dirname(to), { recursive: true });
      copyFileSync(join(temp, filename), to, constants.COPYFILE_EXCL);
      console.log(`Kept ${to}`);
    }
  }
  console.log(`Checked ${packages.length} archives with ${entries.length} entries.`);
} finally {
  rmSync(temp, { recursive: true, force: true });
}
