import { llms, loader } from 'fumadocs-core/source';
import { metaSchema, pageSchema } from 'fumadocs-core/source/schema';
import { defineDocs } from 'fumadocs-mdx/macro';
import { z } from 'zod';
import { Ms, Size } from '@/components/figures/tables';
import { i18n } from './i18n';
import { range } from './results';
import { released } from './shared';
import { engineTable, parserTable, reactTable, sizeTable, staysTable, toMarkdown, type Value } from './tables';

const docs = defineDocs({
  dir: 'content/docs',
  // A headline takes the place of the title on the page itself.
  docs: { schema: pageSchema.extend({ headline: z.string().optional() }) },
  meta: { schema: metaSchema },
});

export const source = loader(docs.toFumadocsSource(), { baseUrl: '/docs', i18n });

/** The heading of a page. Numbers in it come from the measurements. */
export function headline({ title, headline = title }: { title: string; headline?: string }): string {
  return headline.replace(/\{(\w+)\}/g, (all, key) => range()[key as 'least' | 'most'] ?? all);
}

/** Figures that hold numbers are written out as tables, other figures are left out. */
function figures(markdown: string): string {
  const tables: Record<string, (props: Record<string, string>) => string> = {
    Race: ({ locale }) => toMarkdown(reactTable(locale!, 'total')),
    ReactTable: ({ locale, value }) => toMarkdown(reactTable(locale!, value as Value)),
    SizeTable: ({ locale }) => toMarkdown(sizeTable(locale!)),
    StaysTable: ({ locale }) => toMarkdown(staysTable(locale!)),
    ParserTable: ({ locale }) => toMarkdown(parserTable(locale!)),
    Engines: ({ locale }) => toMarkdown(engineTable(locale!)),
    Ms: (props) => Ms(props as unknown as Parameters<typeof Ms>[0]),
    Size: (props) => Size(props as unknown as Parameters<typeof Size>[0]),
    Growth: () => '',
    Lab: () => '',
  };
  return markdown
    .replace(/<(\w+)((?:\s+\w+=(?:"[^"]*"|\{[^\n]*?\}))*)\s*\/>/g, (all, name: string, props: string) =>
      tables[name]?.(Object.fromEntries([...props.matchAll(/(\w+)="([^"]*)"/g)].map(([, key, value]) => [key, value]))) ?? all,
    )
    .replace(/^<(Un)?[Rr]eleased>\n([\s\S]*?)^<\/\1[Rr]eleased>\n/gm, (_, un, text) => (released === !un ? text : ''));
}

/** The samples carry checks that the page hides. Leave them out of the Markdown version too. */
function visible(markdown: string): string {
  return markdown
    .replace(/^(```\w+[^\n]*?) twoslash\b/gm, '$1')
    .replace(/^(```[^\n]*\n)(?:(?!```)[^\n]*\n)*?\/\/ ---cut(?:-before)?---\n/gm, '$1')
    .replace(/^\/\/ ---cut-after---\n(?:(?!```)[^\n]*\n)*/gm, '');
}

export const docsLlms = llms(source, {
  renderPage: async (page) =>
    `# ${headline(page.data)}\n\n${page.data.description ?? ''}\n\n${figures(visible(await page.data.getText('processed')))}`,
  renderUrl: (item) => (/^\/.*\.(md|txt)$/.test(item.url) ? `/llms.mdx${item.url}` : item.url),
});
