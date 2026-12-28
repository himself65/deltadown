import type { Metadata, Viewport } from 'next';
import { i18nProvider } from 'fumadocs-ui/i18n';
import { Provider } from '@/components/provider';
import { fonts } from '@/lib/fonts';
import { i18n, pick } from '@/lib/i18n';
import { translations } from '@/lib/layout.shared';
import { summary } from '@/lib/seo';
import { packageName, site } from '@/lib/shared';
import '../global.css';

export const dynamicParams = false;
export const generateStaticParams = () => i18n.languages.map((lang) => ({ lang }));

export async function generateMetadata({ params }: LayoutProps<'/[lang]'>): Promise<Metadata> {
  const { lang } = await params;
  return {
    metadataBase: new URL(site),
    openGraph: { siteName: packageName, type: 'website', locale: pick(lang, { en: 'en_US', zh: 'zh_CN' }) },
    title: { default: packageName, template: `%s · ${packageName}` },
    description: pick(lang, summary),
  };
}

export const viewport: Viewport = {
  themeColor: [
    { media: '(prefers-color-scheme: light)', color: '#fcfcfd' },
    { media: '(prefers-color-scheme: dark)', color: '#0f1012' },
  ],
};

export default async function Layout({ params, children }: LayoutProps<'/[lang]'>) {
  const { lang } = await params;
  return (
    <html lang={lang === 'zh' ? 'zh-CN' : 'en'} className={fonts} suppressHydrationWarning>
      <body className="flex min-h-screen flex-col font-sans">
        <Provider i18n={i18nProvider(translations, lang)}>{children}</Provider>
      </body>
    </html>
  );
}
