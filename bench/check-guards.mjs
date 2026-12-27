// Optional sensitivity check. Run on Node 26 separately from performance measurements.
// Baseline and each one-guard mutant build in separate temporary directories.
// The original assertion bodies are read from finding 4, no Vitest cache needed.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { cpSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');
const guards = [
  ['inline', '!token.inRawBlock &&', '', 'open <code> state reaches the following text'],
  ['inline', "!/[[\\]\\\\`<]/.test(token.text) &&", '', 'markup inside a link label'],
  ['inline', String.raw`/^<\/?[a-zA-Z][a-zA-Z0-9-]*>$/.test(token.raw)`, 'true', 'a comment holding > and a backtick'],
  ['inline', 'if (!prose(span.raw)) break;', '', 'emphasis inside an unfinished link target'],
  ['list', " || src.includes('<')) return;", ') return;', 'an open <a > in an earlier sibling'],
  ['boundaries', "type !== 'def' || raw.includes", 'raw.includes', 'a title crossing a blank line and a quote marker'],
  ['boundaries', 'let local = false;', 'let local = true;', 'a label that opens before a finished code block'],
  ['boundaries', String.raw`local = raw[i - 1] !== '\\';`, 'local = true;', 'the same with an escaped bracket inside the code'],
  ['render', 'last && last.rows.length <= rows.length', 'last', 'a table row that turns into a fence'],
  ['render', 'const key = open.identity;', 'const key = this.cache;', 'two code blocks do not share escaped text'],
  ['render', 'open.token !== token || ', '', 'a finished code block before an open one'],
  ['hook', 'o.tokenizer ||', '', 'custom tokenizer uses stock Marked'],
  ['hook', 'o.extensions ||', '', 'custom extensions uses stock Marked'],
  ['hook', 'o.hooks.emStrongMask !== Hooks.prototype.emStrongMask', 'false', 'custom emStrongMask uses stock Marked'],
];
const names = guards.map(g => g[3]);
const suite = readFileSync(join(root, 'test/review-regressions.test.ts'), 'utf8');
const helperEnd = suite.indexOf('function failOnce(');
const casesStart = suite.indexOf("describe('finding 4:");
assert.ok(helperEnd > 0 && casesStart > helperEnd);
const assertBodies = (suite.slice(0, helperEnd) + suite.slice(casesStart))
  .replace("import { describe, test } from 'vitest';", '');
assert.ok(!assertBodies.includes("from 'vitest'"));
const probe = `
const cases = new Map<string, () => void>();
function test(name: string, run: () => void) {
  if (cases.has(name)) throw new Error('duplicate test ' + name);
  cases.set(name, run);
}
function describe(name: string, run: () => void) { run(); }
${assertBodies}
assert.equal(import.meta.resolve('marked-incremental'), new URL('./dist/index.js', import.meta.url).href);
assert.deepStrictEqual([...cases.keys()], ${JSON.stringify(names)});
const selected = process.argv[2];
const results = [];
for (const [name, run] of cases) {
  if (selected && selected !== name) continue;
  try {
    run();
    results.push({name, status: 'PASS'});
  } catch (e) {
    if (!(e instanceof assert.AssertionError)) throw e;
    const kind = e.operator === 'deepStrictEqual' ? 'token graph' :
      typeof e.actual === 'number' ? 'delegation counter' : 'HTML';
    results.push({name, status: 'MISMATCH', kind, detail: e.message.slice(0, 380)});
  }
}
process.stdout.write(JSON.stringify(results));
`;
function replaceOnce(file, before, after) {
  const source = readFileSync(file, 'utf8');
  assert.equal(source.split(before).length, 2, 'Expected exactly one occurrence in ' + file + ' of ' + before);
  const edited = source.replace(before, () => after);
  assert.notEqual(edited, source);
  writeFileSync(file, edited);
}
function node(cwd, args) {
  const proc = spawnSync(process.execPath, args, { cwd, encoding: 'utf8', timeout: 60000,
    env: { ...process.env, PWD: cwd, NO_COLOR: '1' } });
  if (proc.error) throw proc.error;
  if (proc.status !== 0) throw new Error('Child exited ' + (proc.signal ?? proc.status) +
    '\n' + proc.stdout + '\n' + proc.stderr);
  return proc.stdout;
}
function run(guard) {
  const cwd = mkdtempSync(join(tmpdir(), 'p6-guard-'));
  try {
    for (const path of ['package.json', 'tsconfig.json', 'tsconfig.lib.json', 'tsdown.config.ts', 'src']) {
      cpSync(join(root, path), join(cwd, path), { recursive: true });
    }
    symlinkSync(join(root, 'node_modules'), join(cwd, 'node_modules'), 'dir');
    writeFileSync(join(cwd, 'probe.ts'), probe);
    if (guard) replaceOnce(join(cwd, 'src', guard[0] + '.ts'), guard[1], guard[2]);
    node(cwd, ['node_modules/.bin/tsdown', '--config', 'tsdown.config.ts']);
    const results = JSON.parse(node(cwd, ['probe.ts', ...(guard ? [guard[3]] : [])]));
    assert.deepEqual(results.map(r => r.name), guard ? [guard[3]] : names);
    return results;
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
}

const baseline = run();
assert.deepEqual(baseline.filter(r => r.status !== 'PASS'), [], 'Unmodified finding 4 control failed');
console.log('Unmodified control passed ' + baseline.length + '/' + names.length);
let detected = 0, errors = 0;
for (const guard of guards) {
  const [file, before, after, name] = guard;
  try {
    const [result] = run(guard);
    if (result.status === 'MISMATCH') detected++;
    console.log(JSON.stringify({file, before, after, ...result}));
  } catch (error) {
    errors++;
    console.error(JSON.stringify({name, status: 'ERROR', detail: String(error)}));
  }
}
console.log(JSON.stringify({control: baseline.length, mutants: guards.length, detected,
  survived: guards.length - detected - errors, errors}));
if (detected !== guards.length) process.exitCode = 1;
