import type { Metadata } from 'next';
import { Lab } from '@/components/figures/lab';
import { pick } from '@/lib/i18n';
import { sample } from '@/lib/samples';

type Props = PageProps<'/[lang]/playground'>;

const text = (locale: string) =>
  pick(locale, {
    en: {
      title: 'Playground',
      description:
        'Edit the text, choose how much arrives at a time, and step through the writes. Everything runs in this page, and each step is compared with a fresh parse.',
    },
    zh: {
      title: '试一试',
      description: '改文本，选每次写入多少个字符，再一步一步往前走。所有东西都在这个页面里跑，每一步都会和从头解析的结果比对。',
    },
  });

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  return text((await params).lang);
}

export default async function Page({ params }: Props) {
  const { lang } = await params;
  const t = (en: string, zh: string) => pick(lang, { en, zh });
  const { title, description } = text(lang);
  return (
    <main className="mx-auto w-full max-w-(--fd-layout-width) px-4 pt-12 pb-16 sm:px-6">
      <h1 className="text-3xl font-semibold tracking-tight">{title}</h1>
      <p className="mt-4 mb-10 max-w-[65ch] leading-relaxed text-fd-muted-foreground">{description}</p>
      <Lab
        editable
        locale={lang}
        className="h-[clamp(28rem,100svh-24rem,46rem)]"
        samples={[
          { id: 'stream', label: t('An answer', '一段回答'), text: sample('stream', lang), size: 16 },
          { id: 'table', label: t('A long table', '长表格'), text: sample('table', lang), size: 16 },
          { id: 'nested', label: t('Lists and quotes', '列表和引用'), text: sample('nested', lang), size: 16 },
          { id: 'late', label: t('Late link definitions', '写在最后的链接定义'), text: sample('late', lang), size: 16 },
          { id: 'tags', label: t('Tags', '标签'), text: sample('tags', lang), size: 16, grammar: true },
          { id: 'cjk', label: t('Chinese text', '中文'), text: sample('cjk', lang), size: 4, grammar: true },
        ]}
      />
    </main>
  );
}
