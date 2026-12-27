import { must } from '@/lib/must';
import { ServerCodeBlock } from 'fumadocs-ui/components/codeblock.rsc';
import Link from 'next/link';
import { Curtain } from '@/components/figures/curtain';
import { Engines } from '@/components/figures/engines';
import { Lab } from '@/components/figures/lab';
import { Race } from '@/components/figures/race';
import { dark, light } from '@/lib/code-theme';
import { digits } from '@/lib/format';
import { pick } from '@/lib/i18n';
import { pieces, record } from '@/lib/record';
import { engines, range } from '@/lib/results';
import { sample } from '@/lib/samples';
import { packageName, released, repository } from '@/lib/shared';

export default async function Page({ params }: PageProps<'/[lang]'>) {
  const { lang } = await params;
  const t = (en: string, zh: string) => pick(lang, { en, zh });
  const text = sample('stream', lang);
  const size = lang === 'zh' ? 8 : 16;
  const writes = record(pieces(text, size));
  const hermes = must(engines.results.find(({ engine }) => engine === 'Hermes'));
  const { least, most } = range();
  return (
    <main className="home mx-auto w-full max-w-(--fd-layout-width) px-4 sm:px-6">
      <Curtain text={text} writes={writes} locale={lang} play className="h-72 sm:h-[clamp(27rem,100svh-12.5rem,46rem)]">
        <div className="pointer-events-none absolute bottom-0 left-0 max-w-[36rem] max-sm:hidden">
          <Heading locale={lang} />
        </div>
      </Curtain>
      <div className="mt-10 sm:hidden">
        <Heading locale={lang} />
      </div>

      <section>
        <Lead title={t('Write a chunk, get the whole document', '写进一段，拿回整篇')}>
          {t(
            'Step through an answer as it arrives. After every write you have the tokens that Marked returns for the whole text so far. Yellow marks what that one write read, and on the right is what the reader sees.',
            '一步一步看回答是怎么到的。每写一次，拿到的都和 Marked 解析到目前为止的全文一样。左边标黄的，是这一次写入读到的部分；右边是读者看到的样子。',
          )}
        </Lead>
        <Lab
          locale={lang}
          samples={[
            { id: 'stream', label: t('An answer', '一段回答'), text, size },
            { id: 'table', label: t('A long table', '长表格'), text: sample('table', lang), size: 16 },
            { id: 'nested', label: t('Lists and quotes', '列表和引用'), text: sample('nested', lang), size: 16 },
          ]}
        />
      </section>

      <section>
        <Lead title={t(`${least} to ${most} times faster than Streamdown`, `比 Streamdown 快 ${least} 到 ${most} 倍`)}>
          {t(
            'All updates while one answer arrives, added up, each from the text to the DOM. Choose a text, or run it on the device in front of you.',
            '一个回答从头到尾，把每次更新的时间加起来，从拿到文字算到写进 DOM。可以换一种文字，也可以在你手上这台设备跑一遍。',
          )}
        </Lead>
        <Race locale={lang} />
        <p className="mt-6">
          <More href={`/${lang}/docs/benchmarks`}>{t('All results, and where others are faster', '全部结果，以及别人更快的地方')}</More>
        </p>
      </section>

      <section className="grid gap-x-12 gap-y-10 lg:grid-cols-[5fr_7fr]">
        <div className="min-w-0">
          <Lead title={t('Tags from your prompt, drawn by your components', '提示词里约定的标签，用你的组件画出来')}>
            {t(
              'Ask the model to put a ticker or a source in a tag, and declare the tag once. It arrives as a token that knows its text, its attributes, and whether it is complete. A half-written opening tag never shows.',
              '让模型把股票代码、来源写进标签里，声明一次就行。它会变成一个 token：有文字，有属性，知道自己写完没有。写到一半的开头标签不会露出来。',
            )}
          </Lead>
          <Code lang="tsx" code={tagCode} />
          <p className="mt-5"><More href={`/${lang}/docs/tags`}>{t('How tags work', '标签怎么用')}</More></p>
        </div>
        <Lab
          locale={lang}
          className="h-[34rem] lg:h-[30rem]"
          samples={[{ id: 'tags', label: t('With tags', '带标签的回答'), text: sample('tags', lang), size: 8, grammar: true }]}
        />
      </section>

      <section>
        <Lead title={t('Fast in every engine', '换个引擎也一样快')}>
          {t(
            `The time is saved by reading less, not by the tricks of one engine. In Hermes, Marked needs ${digits(hermes.again.p95)} ms to read a long answer again, more than a whole frame at 120 Hz. One write takes ${digits(hermes.write.p95)} ms.`,
            `省时间靠的是少读，不是某个引擎的优化。在 Hermes 里，把一个长回答从头解析一遍要 ${digits(hermes.again.p95)} ms，120 Hz 下已经超过一帧；写入一次只要 ${digits(hermes.write.p95)} ms。`,
          )}
        </Lead>
        <Engines locale={lang} />
      </section>

      <section className="grid gap-x-12 gap-y-16 lg:grid-cols-2">
        <div className="min-w-0">
          <Lead title={t('Start', '开始用')}>
            {released
              ? t('In React, pass the complete text so far. Everywhere else, write only the new text.', '在 React 里，传到目前为止的全文；其他地方，只写入新的文字。')
              : t('Not on npm yet. The quick start shows how to build the packages from the repository.', '还没有发到 npm。快速上手里写了怎么从仓库打包。')}
          </Lead>
          <Code lang="tsx" code={startCode[lang === 'zh' ? 'zh' : 'en']} />
          <p className="mt-5 flex gap-6">
            <More href={`/${lang}/docs/quick-start`}>{t('Quick start', '快速上手')}</More>
            <More href={`/${lang}/playground`}>{t('Playground', '试一试')}</More>
          </p>
        </div>
        <div className="min-w-0">
          <Lead title={t('Or hand it to a coding agent', '或者交给编程 agent')}>
            {t(
              'Paste this into Claude Code, Codex or Cursor. The page has the steps, a check against your own answers, and rules for AGENTS.md.',
              '把这段发给 Claude Code、Codex 或 Cursor。链接里写了步骤、怎么用你自己的回答来检查，还有放进 AGENTS.md 的规则。',
            )}
          </Lead>
          <Code lang="txt" code={prompt(lang)} wrap />
          <p className="mt-5"><More href={`/${lang}/docs/agents`}>{t('For coding agents', '给 agent 用')}</More></p>
        </div>
      </section>

      <footer className="mt-32 flex flex-wrap items-baseline justify-between gap-x-8 gap-y-3 border-t py-8 text-sm text-fd-muted-foreground">
        <span>{packageName}, MIT © 2026 Alex Yang</span>
        <span className="flex gap-6">
          <a href={repository} className="hover:text-fd-foreground">GitHub</a>
          <a href={`${repository}/blob/main/LICENSE`} className="hover:text-fd-foreground">{t('License', '许可证')}</a>
        </span>
      </footer>
    </main>
  );
}

const tagCode = `import { Markdown } from '@deltadown/react';

<Markdown
  options={{ tags: { reference: { attributes: ['url'] } } }}
  tags={{
    stock: ({ text }) => <Quote ticker={text} />,
    reference: ({ attributes, done }) =>
      done && <Source url={attributes.url} />,
  }}
>
  {answer}
</Markdown>`;

const startCode = {
  en: `// React
<Markdown parseIncompleteMarkdown={streaming}>{textSoFar}</Markdown>

// everything else
const stream = createIncrementalLexer();
for await (const newText of answer) draw(stream.write(newText));`,
  zh: `// React
<Markdown parseIncompleteMarkdown={streaming}>{textSoFar}</Markdown>

// 其他情况
const stream = createIncrementalLexer();
for await (const newText of answer) draw(stream.write(newText));`,
};

const prompt = (locale: string) => {
  const page = `${repository}/blob/main/apps/website/content/docs/agents.${locale === 'zh' ? 'zh.' : ''}mdx`;
  return pick(locale, {
    en: `Use ${packageName} for the streaming Markdown in this project. Follow the steps on this page, and tell me what changed: ${page}`,
    zh: `这个项目里的流式 Markdown 改用 ${packageName}。照这一页的步骤做，做完告诉我改了什么：${page}`,
  });
};

function Heading({ locale }: { locale: string }) {
  const { least, most } = range();
  return (
    <>
      <h1 className="text-4xl font-semibold tracking-tight text-balance sm:text-5xl">
        {pick(locale, { en: 'A Markdown parser for text that is still arriving.', zh: '流式输出用的 Markdown 解析器' })}
      </h1>
      <p className="mt-5 max-w-[34rem] text-lg leading-relaxed text-fd-muted-foreground">
        {pick(locale, {
          en: `Write each chunk as it comes and get the whole document back as Marked tokens. Only the end of the text is read again. In React, that is ${least} to ${most} times faster than Streamdown.`,
          zh: `模型每吐一段就写入一次，拿回到目前为止全文的 Marked token。前面读过的不再重读，只读末尾。在 React 里，比 Streamdown 快 ${least} 到 ${most} 倍。`,
        })}
      </p>
      <p className="pointer-events-auto mt-7 flex gap-6 font-medium">
        <More href={`/${locale}/docs`}>{pick(locale, { en: 'Read the docs', zh: '看文档' })}</More>
        <More href={`/${locale}/docs/streamdown`}>{pick(locale, { en: 'Coming from Streamdown', zh: '从 Streamdown 迁移' })}</More>
      </p>
    </>
  );
}

function Lead({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <div className="mb-10 max-w-[65ch]">
      <h2 className="text-2xl font-semibold tracking-tight text-balance sm:text-3xl">{title}</h2>
      <p className="mt-4 leading-relaxed text-fd-muted-foreground">{children}</p>
    </div>
  );
}

const More = ({ href, children }: { href: string; children: React.ReactNode }) => (
  <Link href={href} className="underline decoration-fd-muted-foreground/50 underline-offset-4 hover:decoration-fd-foreground">
    {children}
  </Link>
);

const Code = ({ wrap, ...props }: { lang: string; code: string; wrap?: boolean }) => (
  <ServerCodeBlock {...props} themes={{ light, dark }} codeblock={{ className: wrap ? 'code-wrap my-0' : 'my-0' }} />
);
