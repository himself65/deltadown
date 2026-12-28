import type { MetadataRoute } from 'next';
import { i18n } from '@/lib/i18n';
import { site } from '@/lib/shared';
import { source } from '@/lib/source';

export const dynamic = 'force-static';

export default function sitemap(): MetadataRoute.Sitemap {
  return i18n.languages.flatMap((lang) =>
    [`/${lang}`, `/${lang}/playground`, ...source.getPages(lang).map(({ url }) => url)].map((path) => ({ url: `${site}${path}/` })));
}
