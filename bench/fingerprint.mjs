import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { cases } from '../fixtures/cases.ts';

const hash = (value) => createHash('sha256').update(value).digest('hex');
export const fingerprint = {
  library: hash(readFileSync(new URL('../dist/index.js', import.meta.url))),
  inputs: hash(JSON.stringify(cases())),
};
