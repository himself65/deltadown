import { fingerprint } from './fingerprint.mjs';
// Manual, machine-local performance check. It never selects or reruns samples.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (name) => JSON.parse(readFileSync('results/' + name + '.json', 'utf8'));
const { info, samples } = read('timing');
const { info: env, groups } = read('mixed');
const id = 'mixed-gfm';
const arm = 'vecto-main';
const { updates, runs } = samples[id];
const audit = read('audit')[id];
for (const id of [info.fingerprint, env.fingerprint, audit.incremental.fingerprint])
  assert.deepEqual(id, fingerprint, 'The benchmark, audit and current build must agree');
assert.equal(info.version, env.node);
assert.equal(info.cpu, env.cpu);
assert.equal(updates, 61);
assert.equal(info.rounds, 20);
assert.equal(groups.rotation.length, 6);
for (const name of ['incremental', arm]) assert.equal(audit[name].exact, updates);

const target = 1.20;
function check(name, times) {
  assert.equal(times.incremental.length, info.rounds);
  assert.equal(times[arm].length, info.rounds);
  const ratios = times[arm].map((ms, i) => ms / times.incremental[i]).sort((a, b) => a - b);
  assert.ok(ratios.every((v) => Number.isFinite(v) && v > 0));
  const median = (ratios[9] + ratios[10]) / 2;
  const above = ratios.filter((v) => v > target).length;
  console.log(name, median.toFixed(4) + 'x', above + '/20 rounds above target');
  return median > target;
}

const passed = [check('suite', {
  incremental: runs.incremental.map((r) => r.wall),
  [arm]: runs[arm].map((r) => r.wall),
})];
for (const [i, { writes, times }] of groups.rotation.entries()) {
  assert.equal(writes, updates);
  passed.push(check('process ' + (i + 1), times));
}
if (passed.includes(false)) {
  console.error('At least one paired median did not exceed 1.20x.');
  process.exitCode = 1;
}
