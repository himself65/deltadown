import { cases } from '../../../packages/deltadown/fixtures/cases.ts';

const titles: Record<string, string> = {
  'table-random-200': 'Table · 200 rows',
  'table-500': 'Table · 500 rows',
  'mixed-gfm': 'Mixed Markdown',
  'rich-long': 'Inline formatting',
  'plain-long': 'Plain paragraph',
  'short-paragraphs': 'Short paragraphs',
  'fence-long': 'Code block',
  'late-defs': 'Late references',
  'cue-review': 'Dense multilingual text',
  'last-bus': 'Short reply',
  inspections: 'Nested lists',
  'transfer-guide': 'Reference guide',
  'departure-board': 'Table · CRLF',
  'dispatch-log': 'Dispatch log',
  'display-preview': 'HTML and code',
};

const streams = cases();
export const examples = Object.entries(titles).map(([id, label]) => {
  const stream = streams.find((item) => item.id === id);
  if (!stream) throw new Error(`Missing fixture ${id}`);
  return { id, label, chunks: stream.chunks, text: stream.chunks.join('') };
});

export type Input = (typeof examples)[number];
export const defaultInput = examples.find((input) => input.id === 'table-random-200');
export const maxLength = 32000;
export const sizes = [64, 128, 256, 512];

export function split(text: string, size: number) {
  if (!Number.isSafeInteger(size) || size < 1) throw new RangeError('Invalid chunk size');
  const chunks: string[] = [];
  for (let i = 0; i < text.length; i += size) chunks.push(text.slice(i, i + size));
  return chunks;
}
