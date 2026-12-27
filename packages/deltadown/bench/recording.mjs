// An offline integrity check for an existing token benchmark recording.
// Keep separate from timing so the run never selects a new set of samples.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { fingerprint } from './fingerprint.mjs';

const args = process.argv.slice(2);
assert.ok(args.length === 0 || (args.length === 1 && args[0] === '--record'));
const manifest = 'results/recording.json';
const json = (path) => JSON.parse(readFileSync(path, 'utf8'));
const digest = (file) => createHash('sha256').update(readFileSync(file)).digest('hex');
const entries = (paths) => Object.fromEntries(paths.map((file) => [file, digest(file)]));
const controls = [
  '../../package-lock.json', '../../node_modules/marked/lib/marked.esm.js',
  ...['arms', 'compare', 'fingerprint', 'audit', 'replies', 'mixed', 'independent', 'isolated',
    'phase-report', 'target', 'readmes', 'unseen', 'other-docs'].map((name) => 'bench/' + name + '.mjs'),
  'bench/baselines/previous.mjs', 'bench/baselines/fetch-vecto-hawk.mjs',
  'bench/baselines/setup-streamdown-qwen.mjs',
  ...['vecto-main', 'vecto', 'hawk', 'streamdown', 'qwen'].map((name) => 'bench/baselines/' + name + '.mjs'),
  ...['.prior', '.p2', '.p6'].map((name) => 'bench/baselines/' + name + '/dist/index.js'),
  ...['hawk/markdown', 'vecto/incrementalLex', 'vecto-main/runnable',
    'vecto-main/markdown-container', 'vecto-main/markdown-footnote']
    .map((name) => 'bench/baselines/.vecto-hawk/' + name + '.ts'),
  ...['qwen', 'qwen-stock', 'isolated', 'windowed', 'streamdown']
    .map((name) => 'bench/baselines/.streamdown-qwen/' + name + '.mjs'),
];

const groups = ['timing', 'mixed', 'tails', 'independent', 'isolated', 'isolated-phase',
  'isolated-local', 'isolated-fences'];
const data = entries([...groups, 'audit', 'readmes', 'unseen', 'other-docs'].map((name) => 'results/' + name + '.json'));
const recorded = {
  fingerprint, controls: entries(controls), data,
  marked: json('../../node_modules/marked/package.json').version,
};
if (args[0] === '--record') {
  const primary = json('results/timing.json').info;
  assert.equal(primary.rounds, 20);
  assert.equal(recorded.marked, '18.1.2');
  for (const group of groups) {
    const { info } = json('results/' + group + '.json');
    assert.deepEqual(info.fingerprint, fingerprint, group);
    assert.equal(info.node ?? info.version, primary.version, group);
    assert.equal(info.cpu, primary.cpu, group);
  }
  for (const name of ['readmes', 'unseen', 'other-docs']) {
    const corpus = json('results/' + name + '.json');
    assert.equal(corpus.info.node, primary.version);
    assert.equal(corpus.info.cpu, primary.cpu);
    assert.equal(corpus.protocol.library, fingerprint.library);
    assert.equal(corpus.protocol.previous, digest('bench/baselines/.p6/dist/index.js'));
  }
  for (const row of Object.values(json('results/audit.json')))
    assert.deepEqual(row.incremental.fingerprint, fingerprint);
  writeFileSync(manifest, JSON.stringify(recorded, null, 2) + '\n');
} else {
  assert.deepEqual(recorded, json(manifest),
    'Token benchmark controls, fixture, bundle or stored samples differ from the recording');
}
console.log(controls.length + ' control and driver files, ' + Object.keys(data).length +
  ' result files, the library bundle and the token fixture schedule checked.');
