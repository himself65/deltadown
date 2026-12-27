// Frozen by package metadata and size before tokenization. See other-docs.md.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { split } from './replies.mjs';

const files = [
  ['playwright', 'lib/agents/playwright-test-coverage.prompt.md'],
  ['tsdown', 'skills/tsdown/SKILL.md'],
  ['marked', 'man/marked.1.md'],
  ['typescript', 'SECURITY.md'],
  ['jsonc-parser', 'SECURITY.md'],
  ['jsonc-parser', 'CHANGELOG.md'],
  ['playwright', 'lib/agents/playwright-test-generator.agent.md'],
  ['@manypkg/tools', 'CHANGELOG.md'],
  ['playwright-core', 'lib/tools/skills/playwright-component-testing/references/gallery-spec.md'],
  ['@manypkg/find-root', 'CHANGELOG.md'],
  ['get-tsconfig', 'skills/get-tsconfig/SKILL.md'],
  ['get-tsconfig', 'skills/get-tsconfig/MIGRATION.md'],
  ['@manypkg/get-packages', 'CHANGELOG.md'],
  ['playwright-core', 'lib/tools/skills/playwright-cli/SKILL.md'],
];

const read = (path) => readFileSync(new URL('../' + path, import.meta.url));
const sha = (bytes) => createHash('sha256').update(bytes).digest('hex');
const load = (path) => JSON.parse(read(path).toString('utf8'));
const lock = load('../../package-lock.json').packages;
export const otherDocs = files.map(([name, file]) => {
  const dir = 'node_modules/' + name;
  const { version } = load('../../' + dir + '/package.json');
  assert.equal(version, lock[dir].version, 'Restore the locked version of ' + name);
  const bytes = read('../../' + dir + '/' + file);
  const source = bytes.toString('utf8');
  assert.ok(Buffer.from(source).equals(bytes), 'Invalid UTF-8 in ' + name + '/' + file);
  return { name, version, file, size: bytes.length, digest: sha(bytes), source };
});
export const manifest = otherDocs.map(({ source, ...metadata }) => metadata);
export const targets = [16, 80, 192];
export const seeds = [79101, 79102, 79103];
export const schedules = targets.map((target, i) =>
  otherDocs.map(({ source }) => split(source, target, seeds[i])),
);
assert.equal(sha(JSON.stringify(manifest)), '784b03722f9fb0b79620f4da478919c3a33bb1c2186b5e370d6a80306e927570');
assert.equal(sha(JSON.stringify(schedules)), '5a365005fdb184c4ea5d637ba2bad8ff4441ea0a0dd04f8d25c9b5ae5680653b');

if (import.meta.main) {
  const writes = schedules.map((group) => group.reduce((total, chunks) => total + chunks.length, 0));
  console.log(JSON.stringify({ manifest, targets, seeds, writes }, null, 2));
}
