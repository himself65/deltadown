import { createHash } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { cases } from '../fixtures/cases.ts';

const hash = (value) => createHash('sha256').update(value).digest('hex');
// Hash the exact chunks, preserving document order and stream boundaries.
export const scheduleHash = (schedules) => hash(JSON.stringify(schedules));

const dist = new URL('../dist/', import.meta.url);
const built = readdirSync(dist).filter((name) => /^(?!view).*\.js$/.test(name)).sort();

export const fingerprint = {
  library: hash(built.map((name) => readFileSync(new URL(name, dist), 'utf8')).join('\n')),
  inputs: scheduleHash(cases()),
};
