// Packs every package, checks the archives outside the repository and can keep them for a release.
// Usage: node scripts/pack.mjs [output-directory] [--tag <release tag>]
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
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
import { dirname, join, resolve } from 'node:path';
import { parseArgs } from 'node:util';

const root = resolve(import.meta.dirname, '..');
const installed = join(root, 'node_modules');
const { values, positionals } = parseArgs({
  allowPositionals: true,
  options: { tag: { type: 'string' } },
});
const [output, ...extra] = positionals;
assert(!extra.length, 'Usage: node scripts/pack.mjs [output-directory] [--tag <release tag>]');

// In the order of a release: a package comes after those it needs.
const packages = [
  'deltadown',
  'dom',
  'react',
  'react-native',
  'vue',
  'svelte',
  'solid',
  'angular',
].map((name) => ({
  directory: join(root, 'packages', name),
  manifest: JSON.parse(readFileSync(join(root, 'packages', name, 'package.json'), 'utf8')),
}));
const bundled = new Set(['@deltadown/svelte', '@deltadown/react-native']);
const versions = new Map(packages.map(({ manifest }) => [manifest.name, manifest.version]));

/** The version is on npm already. Any answer but "not found" stops the release. */
function published({ name, version }) {
  const { status, stdout } = spawnSync('npm', ['view', `${name}@${version}`, 'version', '--json'], {
    encoding: 'utf8',
  });
  if (status === 0) return stdout.trim() !== '';
  assert.equal(JSON.parse(stdout).error?.code, 'E404', `npm did not answer for ${name}: ${stdout}`);
  return false;
}

if (values.tag !== undefined) {
  const tags = packages.map(({ manifest: { name, version } }) =>
    name === 'deltadown' ? `v${version}` : `${name}@${version}`,
  );
  assert(tags.includes(values.tag), `The tag ${values.tag} is none of ${tags.join(', ')}`);
}

const temp = mkdtempSync(join(tmpdir(), 'deltadown-packages-'));
try {
  const modules = join(temp, 'node_modules');
  const entries = [];
  for (const { directory, manifest } of packages) {
    const { name, version, exports, dependencies = {}, peerDependencies = {} } = manifest;
    assert(!manifest.private, `${name} is private`);
    const needs = { ...dependencies, ...peerDependencies };
    for (const [other, range] of Object.entries(needs))
      if (versions.has(other)) assert.equal(range, versions.get(other), `${name} needs ${other}`);

    const [{ filename, files }] = JSON.parse(
      execFileSync(
        'npm',
        ['pack', '--json', '--offline', '--ignore-scripts', '--pack-destination', temp],
        { cwd: directory, encoding: 'utf8' },
      ),
    );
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
    const release = values.tag !== undefined;
    const kept = release ? packages.filter(({ manifest }) => !published(manifest)) : packages;
    assert(kept.length, 'npm has all these versions already');
    for (const [i, { manifest }] of kept.entries()) {
      const { name, version, filename } = manifest;
      if (release) assert.notEqual(version, '0.0.0', `${name} has no version yet`);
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
