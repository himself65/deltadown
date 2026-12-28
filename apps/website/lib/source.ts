import { must } from '@/lib/must';
import { llms, loader } from 'fumadocs-core/source';
import { metaSchema, pageSchema } from 'fumadocs-core/source/schema';
import { defineDocs } from 'fumadocs-mdx/macro';
import { z } from 'zod';
import { ColorTime, Ms, Size } from '@/components/figures/tables';
import { i18n } from './i18n';
import { range } from './results';
import { released, site } from './shared';
import { engineTable, memoryTable, parserTable, reactTable, sizeTable, staysTable, toMarkdown, type Value } from './tables';

const docs = defineDocs({
  dir: 'content/docs',
  // A headline takes the place of the title on the page itself.
  docs: { schema: pageSchema.extend({ headline: z.string().optional() }) },
  meta: { schema: metaSchema },
});

export const source = loader(docs.toFumadocsSource(), { baseUrl: '/docs', i18n });

/** The heading of a page. Numbers in it come from the measurements. */
export function headline({ title, headline = title }: { title: string; headline?: string }): string {
  return headline.replace(/\{(\w+)\}/g, (all, key: string) => (range() as Record<string, string>)[key] ?? all);
}

/** Figures that hold numbers are written out as tables, other figures are left out. */
function figures(markdown: string): string {
  const tables: Record<string, (props: Record<string, string>) => string> = {
    Race: ({ locale }) => toMarkdown(reactTable(must(locale), 'total')),
    ReactTable: ({ locale, value }) => toMarkdown(reactTable(must(locale), value as Value)),
    SizeTable: ({ locale }) => toMarkdown(sizeTable(must(locale))),
    MemoryTable: ({ locale }) => toMarkdown(memoryTable(must(locale))),
    StaysTable: ({ locale }) => toMarkdown(staysTable(must(locale))),
    ParserTable: ({ locale }) => toMarkdown(parserTable(must(locale))),
    Engines: ({ locale }) => toMarkdown(engineTable(must(locale))),
    Ms: (props) => Ms(props as unknown as Parameters<typeof Ms>[0]),
    Size: (props) => Size(props as unknown as Parameters<typeof Size>[0]),
    ColorTime: (props) => ColorTime(props as unknown as Parameters<typeof ColorTime>[0]),
    StyledDemo: () => '',
    Growth: () => '',
    Lab: () => '',
  };
  return markdown
    .replace(/<(\w+)((?:\s+\w+=(?:"[^"]*"|\{[^\n]*?\}))*)\s*\/>/g, (all, name: string, props: string) =>
      tables[name]?.(Object.fromEntries([...props.matchAll(/(\w+)="([^"]*)"/g)].map(([, key = '', value = '']) => [key, value] as const))) ?? all,
    )
    .replace(/^<(Un)?[Rr]eleased>\n([\s\S]*?)^<\/\1[Rr]eleased>\n/gm, (_, un: string | undefined, text: string) => (released === !un ? text : ''));
}

/** The samples carry checks that the page hides. Leave them out of the Markdown version too. */
function visible(markdown: string): string {
  return markdown
    .replace(/^(```\w+[^\n]*?) twoslash\b/gm, '$1')
    .replace(/^(```[^\n]*\n)(?:(?!```)[^\n]*\n)*?\/\/ ---cut(?:-before)?---\n/gm, '$1')
    .replace(/^\/\/ ---cut-after---\n(?:(?!```)[^\n]*\n)*/gm, '');
}

/** The pages link to files of the repository. A reader of the Markdown version needs the address of that version. */
function links(markdown: string, url: string): string {
  // The introduction is the file `index` in the folder, and `docs.md` on the site.
  const base = `${site}/llms.mdx${url.replace(/\/docs$/, '/docs/index')}`;
  return markdown.replace(/\]\((\.\.?\/[^)#\s]*)\.mdx(#[^)\s]*)?\)/g, (_, path: string, hash = '') =>
    `](${new URL(path, base).href.replace(/\/index$/, '')}.md${String(hash)})`);
}

export const docsLlms = llms(source, {
  renderPage: async (page) =>
    `# ${headline(page.data)}\n\n${page.data.description ?? ''}\n\n${links(figures(visible(await page.data.getText('processed'))), page.url)}`,
  renderUrl: (item) => (/^\/.*\.(md|txt)$/.test(item.url) ? `/llms.mdx${item.url}` : item.url),
});
