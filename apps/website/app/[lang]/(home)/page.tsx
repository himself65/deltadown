import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { ServerCodeBlock } from 'fumadocs-ui/components/codeblock.rsc';
import Link from 'next/link';
import { Copy } from '@/components/copy';
import { AnswerCard } from '@/components/figures/answer-card';
import { Browsers } from '@/components/figures/browsers';
import { Duel } from '@/components/figures/duel';
import { Frameworks } from '@/components/figures/frameworks';
import { Race } from '@/components/figures/race';
import { dark } from '@/lib/code-theme';
import { pick } from '@/lib/i18n';
import { range, textLabel } from '@/lib/results';
import { sample } from '@/lib/samples';
import { packageName, released, repository } from '@/lib/shared';

const install = 'npm i -E marked@18.4.4 deltadown @deltadown/react';

export default async function Page({ params }: PageProps<'/[lang]'>) {
  const { lang } = await params;
  const t = (en: string, zh: string) => pick(lang, { en, zh });
  const { least, most } = range();
  return (
    <main className="home">
      <section className="hero">
        <div className="flex flex-col justify-center py-14 ps-(--side) pe-5 lg:py-16">
          <h1>{t('Streaming Markdown, without the slowdown.', '流式 Markdown，越写越长也不变慢')}</h1>
          <p className="mt-6 max-w-[34rem] text-lg leading-relaxed text-fd-muted-foreground sm:text-xl">
            {t(
              `${least} to ${most} times faster than Streamdown. For React, vanilla JavaScript, Vue, Svelte, Solid and Angular.`,
              `比 Streamdown 快 ${least} 到 ${most} 倍。React、Vanilla JavaScript、Vue、Svelte、Solid、Angular 都能用。`,
            )}
          </p>
          {released && (
            <pre className="mt-8 max-w-full self-start overflow-x-auto rounded-md border bg-fd-popover px-4 py-3 font-mono text-sm">
              <span aria-hidden className="text-pen select-none">$ </span>{install}
            </pre>
          )}
          <p className="mt-8 flex flex-wrap gap-3">
            <Link href={`/${lang}/docs/quick-start`} className="home-button" data-main="">{t('Get started', '开始使用')}</Link>
            <Link href={`/${lang}/playground`} className="home-button">{t('Playground', '试一试')}</Link>
          </p>
        </div>
        <div className="hero-side"><AnswerCard text={sample('hero', lang)} locale={lang} /></div>
      </section>

      <section className="home-part">
        <Lead title={t(`${least} to ${most} times faster than Streamdown`, `比 Streamdown 快 ${least} 到 ${most} 倍`)}>
          {t(
            'All updates of one answer added up, from the text to the DOM. Shorter is faster. Long tables and lists gain the most.',
            '把一个回答的所有更新加起来，从拿到文字算到写进 DOM，越短越快。长表格和长列表差得最多。',
          )}
        </Lead>
        <Race locale={lang} />
        <p className="mt-6"><More href={`/${lang}/docs/benchmarks`}>{t('All results, and where others are faster', '全部结果，以及别人更快的地方')}</More></p>
      </section>

      <section className="home-part home-dark dark">
        <Lead title={t('Same answer. Same time to work.', '同一个回答，同样多的时间')}>
          {t(
            'Two real components, live in your browser. Both may work for the same number of milliseconds. Watch who gets there.',
            '两个真实的组件，就在你的浏览器里画。给两边一样多的计算时间，看谁先画完。',
          )}
        </Lead>
        <Duel
          locale={lang}
          name={packageName}
          texts={(['table', 'list', 'answer', 'code'] as const).map((id) => ({ id, label: textLabel(id, lang) }))}
          others={[
            { id: 'streamdown', name: 'Streamdown' },
            { id: 'react-markdown', name: 'react-markdown' },
            { id: 'markdown-to-jsx', name: 'markdown-to-jsx' },
          ]}
        />
      </section>

      <section className="home-part grid items-center gap-x-18 gap-y-12 lg:grid-cols-2">
        <div className="min-w-0">
          <h2>{t('Tags become your components', '标签直接变成你的组件')}</h2>
          <p className="my-6 max-w-[34rem] leading-relaxed text-fd-muted-foreground">
            {t(
              'Claude and other models write XML tags well. Ask for a file, a source or a ticker in a tag, declare it once, and it arrives as your component. A half-written tag never shows.',
              'Claude 这类模型很会写 XML 标签。让它把文件、来源、股票代码写进标签里，声明一次，到页面上就是你的组件。写到一半的标签不会露出来。',
            )}
          </p>
          <div className="home-code dark"><Code lang="tsx" code={tagCode} /></div>
          <p className="mt-6"><More href={`/${lang}/docs/tags`}>{t('How tags work', '标签怎么用')}</More></p>
        </div>
        <div className="flex justify-center rounded-[10px] bg-[#ffb928] px-4 py-10 sm:px-10 sm:py-14">
          <AnswerCard text={sample('files', lang)} locale={lang} />
        </div>
      </section>

      <section className="home-part pt-0!">
        <Lead title={t('Use it with your framework', '你用的框架都能用')}>
          {t(
            'One package for each. All of them read the text with the same code, and only draw what changed. React also has a finished look with buttons.',
            '每个框架一个包，读文字的代码是同一份，只画变了的部分。React 另外还有带按钮的现成样式。',
          )}
        </Lead>
        <Frameworks
          label={t('Framework', '框架')}
          items={frameworks.map(([name, file, language]) => ({
            name,
            code: <Code lang={language} code={readFileSync(join(process.cwd(), 'samples/frameworks', file), 'utf8').trimEnd()} />,
          }))}
        />
        <p className="mt-6"><More href={`/${lang}/docs/frameworks`}>{t('All frameworks, and Preact', '所有框架，以及 Preact')}</More></p>
      </section>

      <section className="home-part pt-0!">
        <Lead title={t('Fast in Safari too', '在 Safari 里也一样快')}>
          {t(
            'It is fast because it reads less, not because of one engine. One update, compared with Marked reading all text again.',
            '快是因为读得少，不靠某个引擎的优化。这里比的是一次更新，和 Marked 把全文重读一遍。',
          )}
        </Lead>
        <Browsers locale={lang} />
      </section>

      <section className="home-part home-yellow grid items-center gap-x-18 gap-y-10 lg:grid-cols-2">
        <div>
          <h2>{t('One component to try it', '换一个组件就能试')}</h2>
          <p className="mt-5 max-w-[32rem] text-lg leading-relaxed text-fd-muted-foreground">
            {t(
              'Or give one sentence to Claude Code, Codex or Cursor, and let it do the change.',
              '也可以把一句话发给 Claude Code、Codex 或 Cursor，让它来改。',
            )}
          </p>
          <div className="mt-8 flex flex-wrap gap-3">
            <Link href={`/${lang}/docs/quick-start`} className="home-button" data-main="">{t('Quick start', '快速上手')}</Link>
            <Copy text={prompt(lang)} label={t('Copy agent prompt', '复制给 agent 的话')} copied={t('Copied', '已复制')} />
          </div>
        </div>
        <div className="home-code dark"><Code lang="tsx" code={startCode} /></div>
      </section>

      <footer className="flex flex-wrap items-baseline justify-between gap-x-8 gap-y-3 px-(--side) py-8 text-sm text-fd-muted-foreground">
        <span>{packageName}, MIT © 2026 Alex Yang</span>
        <span className="flex gap-6">
          <a href={repository} className="hover:text-fd-foreground">GitHub</a>
          <a href={`${repository}/blob/main/LICENSE`} className="hover:text-fd-foreground">{t('License', '许可证')}</a>
        </span>
      </footer>
    </main>
  );
}

const frameworks = [
  ['React', 'react.tsx', 'tsx'],
  ['Vanilla JavaScript', 'vanilla.ts', 'ts'],
  ['Vue', 'vue.vue', 'vue'],
  ['Svelte', 'svelte.svelte', 'svelte'],
  ['Solid', 'solid.tsx', 'tsx'],
  ['Angular', 'angular.ts', 'ts'],
] as const;

const tagCode = `// The model writes:
// <file line="42">src/stream.ts</file> calls …

<Markdown
  options={{ tags: { file: { attributes: ['line'] } } }}
  tags={{ file: ({ text, attributes }) =>
    <OpenFile path={text} line={attributes.line} /> }}
>
  {answer}
</Markdown>`;

const startCode = `import { StyledMarkdown } from '@deltadown/react/ui';

<StyledMarkdown streaming={streaming}>
  {answer}
</StyledMarkdown>`;

const prompt = (locale: string) => {
  const page = `${repository}/blob/main/apps/website/content/docs/agents.${locale === 'zh' ? 'zh.' : ''}mdx`;
  return pick(locale, {
    en: `Use ${packageName} for the streaming Markdown in this project. Follow the steps on this page, and tell me what changed: ${page}`,
    zh: `这个项目里的流式 Markdown 改用 ${packageName}。照这一页的步骤做，做完告诉我改了什么：${page}`,
  });
};

const Lead = ({ title, children }: { title: string; children: React.ReactNode }) => (
  <div className="home-lead">
    <h2>{title}</h2>
    <p>{children}</p>
  </div>
);

const More = ({ href, children }: { href: string; children: React.ReactNode }) => (
  <Link href={href} className="underline decoration-fd-muted-foreground/50 underline-offset-4 hover:decoration-fd-foreground">
    {children}
  </Link>
);

const Code = (props: { lang: string; code: string }) => (
  <ServerCodeBlock {...props} themes={{ light: dark, dark }} codeblock={{ className: 'my-0' }} />
);
