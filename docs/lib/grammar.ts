import type { MarkdownOptions } from 'deltadown';

/** The grammar the samples with tags and Chinese text are written for. */
export const grammar: MarkdownOptions = {
  tags: { stock: {}, reference: { attributes: ['url'] } },
  cjkEmphasis: true,
  singleTilde: false,
  cjkUrlBoundary: true,
};
