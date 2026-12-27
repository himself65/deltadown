// Fetch exact upstream sources for local comparison only. See streamdown-qwen.md.
import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { stripTypeScriptTypes } from 'node:module';

const root = new URL('./.streamdown-qwen/', import.meta.url);
const streamdown = 'vercel/streamdown/c83503dd8d211d70844c1df84c10027d756d63a3/';
const qwen = 'QwenLM/qwen-code/36f7a033d347cf3910cccf3d3afc2cbf5cc78934/';
const cli = qwen + 'packages/harness/cli/src/ui/utils/';

await mkdir(root, { recursive: true });

async function source(path, hash, name) {
  const output = new URL(name, root);
  const url = 'https://raw.githubusercontent.com/' + path;
  let bytes;
  try {
    bytes = await readFile(output);
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    const response = await fetch(url);
    if (!response.ok) throw Error(url + ' returned ' + response.status);
    bytes = Buffer.from(await response.arrayBuffer());
  }
  if (createHash('sha256').update(bytes).digest('hex') !== hash) {
    throw Error('Unexpected upstream content for ' + name);
  }
  await writeFile(output, bytes);
  return bytes.toString('utf8');
}

const [split, tokenizer, windowed] = await Promise.all([
  source(
    streamdown + 'packages/streamdown/lib/parse-blocks.tsx',
    'b8d53ecf3c1dde05f6802459c1964f0d5e0facf85235b63571af45fe4b6a2a6f',
    'parse-blocks.tsx',
  ),
  source(
    cli + 'markdownTokenizer.ts',
    'e91aad7e3753fb67b441baf2de8686cf43ef8374108308f7a10d4110054b1f84',
    'markdownTokenizer.ts',
  ),
  source(
    cli + 'markdownWindowedLexer.ts',
    '0048187df6bcac6b1f68b705ced5ee83aa922054bb34aa8de1e9b68cc43a830b',
    'markdownWindowedLexer.ts',
  ),
  source(
    streamdown + 'LICENSE',
    'b4f9adb7c568904834d0dd6cc98d16c390d21ca32fc17ae7a267715269bd5529',
    'LICENSE.streamdown',
  ),
  source(
    qwen + 'LICENSE',
    '55367b61ccd2a016a0159ad886bd66a3ee6cb5e873d0c75c803c897dd245b075',
    'LICENSE.qwen',
  ),
]);

async function save(name, body) {
  const note =
    '// Local benchmark extraction with types removed. Changes listed in ../streamdown-qwen.md\n';
  await writeFile(new URL(name + '.mjs', root), note + stripTypeScriptTypes(body));
}

await save('streamdown', split + '\nexport function resetBenchmarkCache() { lastParse = null; }\n');

// Keep Qwen's module-global marked.use() on a separate ESM instance.
const isolated = (text) => text.replace("from 'marked'", "from './isolated.mjs'");
await writeFile(
  new URL('isolated.mjs', root),
  "export const { marked, Lexer, Tokenizer } = await import(import.meta.resolve('marked') + '?qwen');\n",
);
await save('windowed', isolated(windowed));
const body = tokenizer.slice(0, tokenizer.indexOf('// Fenced code helpers'));
const core = isolated(body)
  .replace(
    /^import .* from '(chalk|strip-ansi|\.\.\/semantic-colors\.js|\.\.\/themes\/color-utils\.js)';$/gm,
    '',
  )
  .replace('./markdownWindowedLexer.js', './windowed.mjs');
await save('qwen', core);

// Secondary control isolates Qwen's streaming boundary policy from its CLI-specific lexer.
const streaming = body.slice(body.indexOf('export interface StreamingMarkdownLexerState'));
const license = tokenizer.slice(0, tokenizer.indexOf('*/') + 2);
await save(
  'qwen-stock',
  license + "\nimport { marked } from 'marked';\nconst lexMarkdown = marked.lexer;\n" + streaming,
);
console.log('Pinned Streamdown and Qwen Code benchmark sources ready.');
