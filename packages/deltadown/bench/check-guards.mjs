// Optional sensitivity check. Run on Node 26 separately from performance measurements.
// Baseline and each one-guard mutant build in separate temporary directories.
// Use the original assertions from the two regression files without any Vitest cache.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..');
const repository = resolve(root, '../..');
const guards = [
  ['inline', '!token.inRawBlock &&', '', 'open <code> state reaches the following text'],
  ['inline', "!/[[\\]\\\\`<]/.test(token.text) &&", '', 'markup inside a link label'],
  ['inline', String.raw`/^<\/?[a-zA-Z][a-zA-Z0-9-]*>$/.test(token.raw)`, 'true', 'a comment holding > and a backtick'],
  ['inline', 'if (limit < raw.length) break;', '', 'emphasis inside an unfinished link target'],
  ['inline', 'if (/[A-Za-z0-9._+@-]$/.test(span.raw) && /^[A-Za-z0-9._+@-]/.test(next.raw)) break;', '', 'a later domain absorbs apparent emphasis'],
  ['list', ' || /<a/i.test(src)) return;', ') return;', 'an open <a > in an earlier sibling'],
  ['list', 'if (recovering && Object.keys(suffix.links).length) return;', '', 'a definition after a sibling changes a retained link'],
  ['list', "if (child.type === 'text') child.type = 'paragraph';", '', 'an earlier gap promotes only direct text children'],
  ['list', 'if (list.loose !== fresh.loose)', 'if (list.loose && !fresh.loose)', 'a new blank changes earlier items as well'],
  ['boundaries', 'opensAnchor(t)', 'false', 'an earlier anchor is still open after a code span'],
  ['boundaries', "if (type !== 'def') {", 'if (false) {', 'a title crossing a blank line and a quote marker'],
  ['boundaries', 'let local = false;', 'let local = true;', 'a label that opens before a finished code block'],
  ['boundaries', String.raw`local = raw[i - 1] !== '\\';`, 'local = true;', 'the same with an escaped bracket inside the code'],
  ['render', 'last && last.rows.length <= rows.length', 'last', 'a table row that turns into a fence'],
  ['render', 'const key = open.identity;', 'const key = this.cache;', 'two code blocks do not share escaped text'],
  ['render', 'open.token !== token || ', '', 'a finished code block before an open one'],
  ['hook', 'o.tokenizer ||', '', 'custom tokenizer uses stock Marked'],
  ['hook', 'o.extensions ||', '', 'custom extensions uses stock Marked'],
  ['hook', 'o.hooks.emStrongMask !== Hooks.prototype.emStrongMask', 'false', 'custom emStrongMask uses stock Marked'],
];
const narrow = [
  ['boundaries', 'if (!Object.hasOwn(links, tag)) links[tag]', 'links[tag]', 'the first normalized tag wins across successive cuts'],
  ['boundaries', '!fixedDefinition(raw)\n    )', 'false\n    )', 'a later quote can absorb the proposed next definition'],
  ['index', 'links = run.links;', 'links = snapshot.links;', 'an open destination can still become a table'],
  ['index', "if (local[0]?.type === 'def' && local.length > 1)", 'if (false)', 'only the final definition remains live'],
  ['references', 'if (/<a/i.test(block.raw)) return;', '', 'a late definition can hide the closing anchor in a reference link'],
  ['index', 'firstBracket >= start + at || ', '', 'a marker can cross a gap or follow an unrelated marker in the same write'],
  ['index', 'if (local >= 0 && local < at) return true;', '', 'a marker can cross a gap or follow an unrelated marker in the same write'],
  ['index', 'if (!closed) return true;', '', 'a marker can cross a gap or follow an unrelated marker in the same write'],
  ['index', 'closed ??= labelsClosed(snapshot, count);', 'closed = false;', 'a previously closed label rules out recovery on a split marker'],
  ['boundaries', "if (isToken(node, 'link') || isToken(node, 'image')) return false;", '', 'a closing tag in a link label restores the outer state'],
  ['boundaries', "if (isToken(node, 'blockquote')) return true;", '', 'a replaced blockquote can leave earlier inline jobs in the queue'],
  ['boundaries', 'node.rows.some((row) => row.some(uncertain))', 'false', 'a link or a second tag decides the state a block leaves behind'],
  ['references', 'if (/<a/i.test(block.raw)) return;', '', 'it can open in one list item and close in another before a late definition'],
  ['index', 'bracket && chunk.startsWith(', 'false && chunk.startsWith(', 'with escapes, a blank line in the label or a split marker'],
  ['boundaries', 'i < 0 || src[i - 1]', 'src[i - 1]', 'with escapes, a blank line in the label or a split marker'],
  ['boundaries', String.raw`src[i - 1] === '\\' || `, '', 'with escapes, a blank line in the label or a split marker'],
  ['boundaries', String.raw`[\s>*+\-\d.)]`, String.raw`[\s*+\-\d.)]`, 'in every container that can hold one'],
  ['boundaries', String.raw`\d{1,9}(?:$|`, String.raw`\d{1,9}(?:`, JSON.stringify('10. b')],
  ['boundaries', String.raw`\d{1,9}(?:$|`, String.raw`\d{1,8}(?:$|`, JSON.stringify('123456789. b')],
  ['boundaries', String.raw`[*+-](?:\s|$)|`, '', 'text that only starts like a marker ends it'],
  ['boundaries', "if (src[i] === ']') return false;", "if (src[i] === ']') return true;", 'a link followed by a colon'],
];
const names = [...new Set([...guards, ...narrow].map(g => g[3]))];
const suite = readFileSync(join(root, 'test/review-regressions.test.ts'), 'utf8');
const next = readFileSync(join(root, 'test/narrow-rules.test.ts'), 'utf8');
const helperEnd = suite.indexOf('function failOnce(');
const casesStart = suite.indexOf("describe('finding 4:");
const narrowStart = next.indexOf('function everyPrefix(');
assert.ok(helperEnd > 0 && casesStart > helperEnd && narrowStart > 0);
const assertBodies = (suite.slice(0, suite.indexOf('function everyPrefix(')) + suite.slice(casesStart) +
  '\n' + next.slice(narrowStart)).replace("import { describe, test } from 'vitest';", '');
assert.ok(!assertBodies.includes("from 'vitest'"));
guards.push(...narrow);
const probe = `
const cases = new Map<string, () => void>();
function test(name: string, run: () => void) {
  if (cases.has(name)) throw new Error('duplicate test ' + name);
  cases.set(name, run);
}
function describe(name: string, run: () => void) { run(); }
${assertBodies}
assert.equal(import.meta.resolve('deltadown'), new URL('./dist/index.js', import.meta.url).href);
const names = ${JSON.stringify(names)};
for (const key of names) assert.ok(cases.has(key), key);
const selected = process.argv[2];
const results = [];
for (const name of names) {
  const run = cases.get(name)!;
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
  const temp = mkdtempSync(join(tmpdir(), 'mi-guard-'));
  const cwd = join(temp, 'packages/deltadown');
  try {
    mkdirSync(cwd, { recursive: true });
    cpSync(join(repository, 'tsconfig.base.json'), join(temp, 'tsconfig.base.json'));
    for (const path of ['package.json', 'tsconfig.json', 'tsconfig.lib.json', 'tsdown.config.ts', 'src']) {
      cpSync(join(root, path), join(cwd, path), { recursive: true });
    }
    symlinkSync(join(repository, 'node_modules'), join(cwd, 'node_modules'), 'dir');
    cpSync(join(root, 'test/tokens.ts'), join(cwd, 'tokens.ts'));
    writeFileSync(join(cwd, 'probe.ts'), probe);
    if (guard) replaceOnce(join(cwd, 'src', guard[0] + '.ts'), guard[1], guard[2]);
    node(cwd, ['node_modules/.bin/tsdown', '--config', 'tsdown.config.ts']);
    const results = JSON.parse(node(cwd, ['probe.ts', ...(guard ? [guard[3]] : [])]));
    assert.deepEqual(results.map(r => r.name), guard ? [guard[3]] : names);
    return results;
  } finally {
    rmSync(temp, { recursive: true, force: true });
  }
}

const baseline = run();
assert.deepEqual(baseline.filter(r => r.status !== 'PASS'), [], 'Unmodified regression control failed');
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
