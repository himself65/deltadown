import { createFromSource } from 'fumadocs-core/search/server';
import { source } from '@/lib/source';

export const revalidate = false;

// The index is one static file. The browser downloads it with the first search.
export const { staticGET: GET } = createFromSource(source);
