import { i18n, pick } from './i18n';
import { source } from './source';

export const playground = {
  en: {
    title: 'Playground',
    description:
      'Edit the text, choose how much arrives at a time, and step through the writes. Everything runs in this page, and each step is compared with a fresh parse.',
  },
  zh: {
    title: '试一试',
    description: '改文本，选每次写入多少个字符，再一步一步往前走。所有东西都在这个页面里跑，每一步都会和从头解析的结果比对。',
  },
};

export interface SitePage { lang: string; path: string; title: string; description?: string }

/** The path of a page of the documentation, without its language. */
export const docsPath = (slugs: string[] = []) => ['docs', ...slugs].join('/');

/** Every page below the first one, in every language. */
export const pages = (): SitePage[] =>
  i18n.languages.flatMap((lang) => [
    { lang, path: 'playground', ...pick(lang, playground) },
    ...source.getPages(lang).map(({ slugs, data: { title, description } }) => ({ lang, path: docsPath(slugs), title, description })),
  ]);
