import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import {
  constants,
  copyFileSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import manifest from '../package.json' with { type: 'json' };

const root = resolve(import.meta.dirname, '..');
const installed = resolve(root, '../../node_modules');
const [output, ...extra] = process.argv.slice(2);
assert(!extra.length, 'Usage: node scripts/check-package.ts [output-directory]');
const filename = `deltadown-${manifest.version}.tgz`;
assert.match(filename, /^deltadown-\d+\.\d+\.\d+[\w.+-]*\.tgz$/);

const consumer = String.raw`
import assert from 'node:assert/strict';
import { Marked, marked, type TokensList } from 'marked';
import { createIncrementalLexer, createMarkdownExtension, type IncrementalLexer } from 'deltadown';
import { createView, type View } from 'deltadown/view';

const stream: IncrementalLexer = createIncrementalLexer();
const render = createIncrementalLexer();
const parser = new Marked(render.extension);
let prefix = '';
for (const chunk of ['A | B\n--- | ---\n1 | [ref]\n', '2 | **tw', 'o**\n\n[ref]', ': /two']) {
  prefix += chunk;
  const tokens: TokensList = stream.write(chunk);
  assert.deepEqual(tokens, marked.lexer(prefix));
  assert.equal(parser.parse(prefix), marked.parse(prefix));
  assert.deepEqual(render.end(), tokens);
}
assert.ok(stream.stats.tables > 0);
assert.equal(stream.end().links.ref?.href, '/two');
stream.reset();
assert.deepEqual(stream.end(), marked.lexer(''));

const options = {tags: {stock: {}}, cjkEmphasis: true, singleTilde: false, cjkUrlBoundary: true};
const answer = createIncrementalLexer(options);
const full = new Marked(createMarkdownExtension(options));
// A different ESM URL gives the host a separate copy of the same Marked release.
const { Marked: Host, Hooks }: typeof import('marked') = await import(import.meta.resolve('marked') + '?host');
assert.notEqual(Host, Marked);
const hosted = new Host(createIncrementalLexer(options).extension);
let source = '';
for (const chunk of ['见 <stock>A', 'BC</stock> **提示：**中', ' 5~6，7~8，https://x.test/，文']) {
  source += chunk;
  assert.deepEqual(answer.write(chunk), full.lexer(source));
  assert.equal(hosted.parse(source), full.parse(source));
  assert.equal(hosted.parseInline(source), full.parseInline(source));
}

// A host can replace hooks on an instance or on a subclass prototype.
class Consumer extends Hooks {
  override provideParser() { return () => 'custom'; }
}
const delegated = createIncrementalLexer(options);
const custom = new Host().setOptions({ hooks: new Consumer() }).use(delegated.extension);
assert.equal(custom.parse(source), 'custom');
const filtered = new Host(delegated.extension).use({ hooks: { processAllTokens: () => [] } });
assert.equal(filtered.parse(source), '');
assert.equal(delegated.stats.writes, 0);

const view = createView();
const before: readonly View[] = view.update('# A &amp; B\n\n**b');
const after = view.update('# A &amp; B\n\n**b** c');
assert.equal(after[0], before[0]);
assert.deepEqual(after[0], {
  kind: 'element', name: 'h1', props: {}, children: [{ kind: 'text', text: 'A & B' }],
});
`;

// What a browser gets. Node.js itself would take the entry with all fast paths.
const browser = String.raw`
import assert from 'node:assert/strict';
import { marked } from 'marked';
import { createIncrementalLexer } from './node_modules/deltadown/dist/index.js';

const stream = createIncrementalLexer();
stream.write('Some');
stream.write(' plain');
assert.equal(stream.stats.literals, 0);
await import('./node_modules/deltadown/dist/fast.js');
await new Promise((done) => setTimeout(done));
assert.deepEqual(stream.write(' words'), marked.lexer('Some plain words'));
assert.equal(stream.stats.literals, 1);
`;

const temp = mkdtempSync(join(tmpdir(), 'deltadown-'));
try {
  execFileSync('pnpm', ['pack', '--config.ignore-scripts=true', '--pack-destination', temp], {
    cwd: root,
    stdio: 'inherit',
  });
  assert.deepEqual(readdirSync(temp), [filename]);
  const archive = join(temp, filename);
  const files = execFileSync('tar', ['-tzf', archive], { encoding: 'utf8' });
  // The entries share code in files with a hash in their names.
  const names = files.trimEnd().split('\n');
  assert.deepEqual(names.filter((name) => !/-[0-9a-f]{8}\.(?:js|d\.ts)$/.test(name)).sort(), [
    'package/LICENSE',
    'package/README.md',
    'package/dist/eager.d.ts',
    'package/dist/eager.js',
    'package/dist/fast.d.ts',
    'package/dist/fast.js',
    'package/dist/index.d.ts',
    'package/dist/index.js',
    'package/dist/view-eager.d.ts',
    'package/dist/view-eager.js',
    'package/dist/view.d.ts',
    'package/dist/view.js',
    'package/package.json',
  ]);

  // Resolve only the packed library, its runtime dependencies and its locally installed peer from the consumer.
  const modules = join(temp, 'node_modules');
  const library = join(modules, 'deltadown');
  mkdirSync(library, { recursive: true });
  execFileSync('tar', ['-xzf', archive, '--strip-components', '1', '-C', library]);
  for (const name of [
    'marked',
    'marked-cjk-friendly',
    'decode-named-character-reference',
    'character-entities',
  ]) {
    symlinkSync(join(installed, name), join(modules, name), 'dir');
  }
  writeFileSync(join(temp, 'package.json'), '{"type":"module","private":true}');
  writeFileSync(join(temp, 'consumer.ts'), consumer);
  const run = (args: string[]) =>
    execFileSync(process.execPath, args, { cwd: temp, stdio: 'inherit' });
  run([
    join(installed, 'typescript/bin/tsc'),
    '--strict',
    '--noEmit',
    '--module',
    'NodeNext',
    '--target',
    'ES2022',
    '--verbatimModuleSyntax',
    '--types',
    'node',
    '--typeRoots',
    join(installed, '@types'),
    'consumer.ts',
  ]);
  run(['consumer.ts']);
  writeFileSync(join(temp, 'browser.js'), browser);
  run(['browser.js']);

  if (output) {
    mkdirSync(output, { recursive: true });
    copyFileSync(archive, join(output, filename), constants.COPYFILE_EXCL);
  }
  console.log(`Checked ${filename} with an isolated TypeScript and ESM consumer.`);
} finally {
  rmSync(temp, { recursive: true, force: true });
}
