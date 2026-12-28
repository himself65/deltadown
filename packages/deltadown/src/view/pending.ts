import {
  createIncrementalLexer,
  isTag,
  type MarkdownOptions,
  type PendingTag,
  type TagToken,
} from '../index.js';

/** A tag of the application whose opening tag is not complete yet. */
export interface ArrivingTag extends TagToken {
  pending: true;
}

export type ReadPending = (token: PendingTag) => ArrivingTag | undefined;

// The name and the attributes that no later text can change. A value without quotes ends at a
// space, and an attribute without a value at the name of the next one.
const complete =
  /^<[a-z][\w-]*(?=[\s/])(?:\s+[a-z:_][\w.:-]*(?:\s*=\s*(?:"[^"]*"|'[^']*'|[^\s"'>][^\s>]*(?=\s))|(?=\s+[a-z:_])))*/i;

/** Reads the start of a tag as soon as its name is complete. */
export function createPendingReader({ tags = {} }: MarkdownOptions): ReadPending {
  // The lexer decides what a tag is, and which attributes it has.
  const stream = createIncrementalLexer({ tags });
  return (token) => {
    const start = complete.exec(token.raw)?.[0];
    const [paragraph] = start ? stream.update(`${start} />`) : [];
    const tag = paragraph && 'tokens' in paragraph ? paragraph.tokens?.[0] : undefined;
    return tag && isTag(tag) ? { ...tag, raw: token.raw, done: false, pending: true } : undefined;
  };
}
