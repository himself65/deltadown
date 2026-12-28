// Lists the packages with a version that npm does not have yet, in the order of a release.
// Usage: node scripts/unpublished.mjs. It needs no installation.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');

// A package comes after those it needs.
export const packages = [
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

/** The version is on npm already. Any answer but "not found" stops the release. */
async function published({ name, version }) {
  const response = await fetch(`https://registry.npmjs.org/${name.replace('/', '%2f')}`);
  if (response.status === 404) return false;
  assert(response.ok, `npm answered ${response.status} for ${name}`);
  return Object.hasOwn((await response.json()).versions, version);
}

/** Version 0.0.0 is a package that has no release yet. */
export async function unpublished() {
  const kept = [];
  for (const item of packages)
    if (item.manifest.version !== '0.0.0' && !(await published(item.manifest))) kept.push(item);
  return kept;
}

if (import.meta.main)
  for (const { manifest } of await unpublished())
    console.log(`${manifest.name}@${manifest.version}`);
