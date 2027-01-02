// The public input strings of the CommonMark and GFM examples, from the Marked 18.1.2 test tree.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';

interface Example {
  markdown: string;
  example: number;
}

function isExample(input: unknown): input is Example {
  return (
    typeof input === 'object' &&
    input !== null &&
    'markdown' in input &&
    typeof input.markdown === 'string' &&
    'example' in input &&
    typeof input.example === 'number'
  );
}

const revision = '5beecae42b0beb07eaccc3a732560f56867a8301';
const sources = {
  'commonmark.0.31.2': '74607b9ed83b756efc75dd96ff7ca4c509ddb4eeea75c8d1467dc15dbce6bac5',
  'gfm.0.29': '586744ab8f12b35e6c6d4e351e49141540ed17bb3810195e71a5c505bb3b1729',
};

async function load([file, digest]: [string, string]) {
  const url =
    'https://raw.githubusercontent.com/markedjs/marked/' +
    revision +
    '/test/specs/gfm/' +
    file +
    '.json';
  const res = await fetch(url);
  if (!res.ok) throw new Error(res.statusText);
  const text = await res.text();
  assert.equal(createHash('sha256').update(text).digest('hex'), digest);
  const examples = JSON.parse(text) as unknown;
  assert.ok(Array.isArray(examples) && examples.length > 0 && examples.every(isExample));
  return { file, examples };
}

/** Downloads the examples of both files and checks their digests. */
export const loadExamples = () => Promise.all(Object.entries(sources).map(load));
