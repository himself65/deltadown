import { zhCN } from '@fumadocs/language/zh-cn';
import { uiTranslations } from 'fumadocs-ui/i18n';
import type { BaseLayoutProps } from 'fumadocs-ui/layouts/shared';
import { Logo } from '@/components/logo';
import { i18n, pick } from './i18n';
import { released, repository } from './shared';

export const translations = i18n.translations().extend(uiTranslations()).preset('zh', zhCN());

export function baseOptions(locale: string): BaseLayoutProps {
  return {
    nav: { title: <Logo />, url: `/${locale}` },
    githubUrl: released ? repository : undefined,
    links: [
      { text: pick(locale, { en: 'Docs', zh: '文档' }), url: `/${locale}/docs`, active: 'nested-url', on: 'nav' },
      { text: pick(locale, { en: 'Benchmarks', zh: '性能对比' }), url: `/${locale}/docs/benchmarks`, on: 'nav' },
      { text: pick(locale, { en: 'Playground', zh: '试一试' }), url: `/${locale}/playground`, on: 'nav' },
    ],
  };
}
