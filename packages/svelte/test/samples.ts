import { page } from '../../deltadown/test/samples.js';
import type { DrawPart, MarkdownProps } from '../src/index.js';
import { html } from '../src/index.js';
import Box from './Box.svelte';
import Chip from './Chip.svelte';
import Formula from './Formula.svelte';
import Link from './Link.svelte';
import Reference from './Reference.svelte';
import Stock from './Stock.svelte';

export const tags = { stock: Stock, reference: Reference };

/** Draws a quote as a box, a word as a chip, and leaves out what is deleted. */
export const part: DrawPart = (part) => {
  if (part.kind === 'text') return part.text === '$A' ? Chip : undefined;
  if (part.kind !== 'element') return undefined;
  if (part.name === 'del') return null;
  return part.name === 'blockquote' ? Box : undefined;
};

/** These are drawn on the server and in the browser. */
export const samples: Record<string, MarkdownProps> = {
  page: { text: page, streaming: false, components: { img: 'img' } },
  open: { text: 'a **bold\n\n- [x] b\n- `c', streaming: true },
  empty: { text: '' },
  parts: { text: 'a *b* ~~c~~ **$A** <stock>D</stock>\n\n> q *r*', tags, part },
  extras: {
    text:
      'A <stock>AAPL</stock>[^1] [*b*](/c "d") <kbd>K</kbd> $$x$$ <b>e</b>\n\n' +
      '```html\n<b>\n```\n\n<script>alert(1)</script>\n\n[^1]: Note.',
    streaming: false,
    options: { footnotes: true, math: true },
    tags,
    components: { a: Link, math: Formula, em: 'i' },
    html,
  },
};
