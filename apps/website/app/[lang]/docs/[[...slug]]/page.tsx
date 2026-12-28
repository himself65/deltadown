import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import {
  DocsBody,
  DocsDescription,
  DocsPage,
  DocsTitle,
  MarkdownCopyButton,
  ViewOptionsPopover,
} from 'fumadocs-ui/layouts/docs/page';
import { createRelativeLink } from 'fumadocs-ui/mdx';
import { getMDXComponents } from '@/components/mdx';
import { cn } from '@/lib/cn';
import { i18n } from '@/lib/i18n';
import { basePath, released, repository, site } from '@/lib/shared';
import { headline, source } from '@/lib/source';

type Props = PageProps<'/[lang]/docs/[[...slug]]'>;

async function find({ params }: Props) {
  const { lang, slug } = await params;
  return source.getPage(slug, lang) ?? notFound();
}

export default async function Page(props: Props) {
  const page = await find(props);
  const { body: MDX, toc } = await page.data.load();
  const markdownUrl = `${basePath}/llms.mdx${page.url}.md`;
  return (
    <DocsPage
      toc={toc}
      full={page.data.full}
      tableOfContent={{ style: 'clerk' }}
      footer={{ className: 'mt-10' }}
    >
      <DocsTitle className={cn('tracking-tight text-balance', page.data.headline ? 'text-4xl sm:text-5xl' : 'text-3xl')}>{headline(page.data)}</DocsTitle>
      <DocsDescription className="mb-4 max-w-[60ch]">{page.data.description}</DocsDescription>
      <div className="page-actions flex items-center gap-5 border-b pb-5">
        <MarkdownCopyButton markdownUrl={markdownUrl} />
        <ViewOptionsPopover
          markdownUrl={markdownUrl}
          githubUrl={released ? `${repository}/blob/main/apps/website/content/docs/${encodeURI(page.path)}` : undefined}
        />
      </div>
      <DocsBody>
        <MDX components={getMDXComponents({ a: createRelativeLink(source, page) })} />
      </DocsBody>
    </DocsPage>
  );
}

export const generateStaticParams = () => source.generateParams();

export async function generateMetadata(props: Props): Promise<Metadata> {
  const { data, url, slugs } = await find(props);
  return {
    title: data.title,
    description: data.description,
    alternates: {
      canonical: `${site}${url}/`,
      languages: Object.fromEntries(i18n.languages.map((lang) => [lang, `${site}/${[lang, 'docs', ...slugs].join('/')}/`])),
    },
  };
}
