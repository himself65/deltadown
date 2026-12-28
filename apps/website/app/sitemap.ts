import type { MetadataRoute } from 'next';
import { i18n } from '@/lib/i18n';
import { pages } from '@/lib/pages';
import { address, languages } from '@/lib/seo';

export const dynamic = 'force-static';

export default function sitemap(): MetadataRoute.Sitemap {
  return [...i18n.languages.map((lang) => ({ lang, path: '' })), ...pages()].map(({ lang, path }) => ({
    url: address(lang, path),
    alternates: { languages: languages(path) },
  }));
}
