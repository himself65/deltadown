import { must } from '@/lib/must';
import type { Library, TextName } from './results';

export const racers: Library[] = ['deltadown-styled', 'streamdown', 'react-markdown', 'markdown-to-jsx'];

export interface Race {
  id: TextName;
  label: string;
  characters: number;
  /** All updates added up, in milliseconds, in the order of `racers`. */
  totals: number[];
}

/** How many times less the first one needs than Streamdown. */
export const times = ([ours, streamdown]: number[]) => must(streamdown) / must(ours);
