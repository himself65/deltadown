import { readFileSync } from 'node:fs';
import { join } from 'node:path';

export const sampleNames = ['stream', 'tags', 'table', 'nested', 'late', 'cjk', 'styled', 'trip', 'parts'] as const;
export type SampleName = (typeof sampleNames)[number];

export function sample(name: SampleName, locale: string): string {
  return readFileSync(join(process.cwd(), 'samples', `${name}.${locale}.md`), 'utf8').trimEnd();
}
