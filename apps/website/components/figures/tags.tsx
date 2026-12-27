import type { TagProps } from '@deltadown/react';
import type { ComponentType } from 'react';

/** The components for the tags in the samples. */
export const tags: Record<string, ComponentType<TagProps>> = {
  stock: ({ text, done }) => (
    <span className="tag-stock" data-open={!done || undefined}>
      {text || '…'}
    </span>
  ),
  file: ({ text, attributes: { line }, done }) => (
    <span className="tag-stock" data-open={!done || undefined}>
      {text || '…'}{line && <span className="text-fd-muted-foreground">:{line}</span>}
    </span>
  ),
  reference: ({ text, attributes: { url }, done }) => {
    if (!done || !url || !/^https?:\/\//i.test(url)) return <span className="tag-source" data-open>…</span>;
    return <a className="tag-source" href={url}>{text || new URL(url).hostname}</a>;
  },
};
