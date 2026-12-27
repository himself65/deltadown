// Execute the exact previous implementation with today's installed Marked.
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
const revision = '21d6fe19f571008f53240d3576bb888483288410';
const bytes = execFileSync('git', ['show', revision + ':index.js']);
if (
  createHash('sha256').update(bytes).digest('hex') !==
  '69162cbe35e7a9313130ece217fa0312e057603dab66b9dea56c6fe014a07020'
)
  throw new Error('Wrong baseline');
mkdirSync(new URL('./.prior/', import.meta.url), { recursive: true });
writeFileSync(new URL('./.prior/index.js', import.meta.url), bytes);
