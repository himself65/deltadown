import type { Metadata } from 'next';
import { i18n, type Locale, pick } from './i18n';
import { basePath, packageName, site } from './shared';

/** What the library is, in two lines. The first page and its preview image break it here. */
export const tagline = {
  en: ['Fast streaming Markdown', 'for AI chat'],
  zh: ['为 AI 对话打造的', '流式 Markdown 渲染库'],
};

export const summary = {
  en: 'Fast streaming Markdown for AI chat. Each update handles only the new text, and the result is the same as Marked’s.',
  zh: '为 AI 对话打造的流式 Markdown 渲染库。每次只处理新增的内容，结果和 Marked 完全一样。',
};

export const homeTitle = (locale: string) =>
  `${packageName} · ${pick(locale, { en: tagline.en.join(' '), zh: tagline.zh.join('') })}`;

/** The full address of a page, such as `docs/react`. Every page is a folder. */
export const address = (locale: string, path = '') => `${site}${basePath}/${locale}/${path && `${path}/`}`;

/** The same page in every language. Who speaks neither gets English. */
export const languages = (path = '') => ({
  en: address('en', path),
  'zh-CN': address('zh', path),
  'x-default': address('en', path),
});

const names: Record<Locale, string> = { en: 'en_US', zh: 'zh_CN' };

/** What search engines and link previews read. `app/og` draws the image for the same path. */
export function seo(locale: string, page: { path?: string; title: string; description?: string }): Metadata {
  const { path = '', title, description } = page;
  const url = address(locale, path);
  const image = { url: `${site}${basePath}/og/${locale}/${path || 'home'}.png`, width: 1200, height: 630, alt: title };
  return {
    description,
    alternates: { canonical: url, languages: languages(path) },
    openGraph: {
      type: path.startsWith('docs') ? 'article' : 'website',
      siteName: packageName,
      locale: pick(locale, names),
      alternateLocale: i18n.languages.filter((name) => name !== locale).map((name) => names[name]),
      url,
      title,
      description,
      images: [image],
    },
    twitter: { card: 'summary_large_image', title, description, images: [image] },
  };
}
