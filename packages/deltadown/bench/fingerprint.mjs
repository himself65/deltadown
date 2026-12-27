import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { cases } from '../fixtures/cases.ts';

const hash = (value) => createHash('sha256').update(value).digest('hex');
// Hash the exact chunks, preserving document order and stream boundaries.
export const scheduleHash = (schedules) => hash(JSON.stringify(schedules));

export const fingerprint = {
  library: hash(readFileSync(new URL('../dist/index.js', import.meta.url))),
  inputs: scheduleHash(cases()),
};
