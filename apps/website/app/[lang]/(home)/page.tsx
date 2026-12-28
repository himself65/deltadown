import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { Metadata } from 'next';
import { ServerCodeBlock } from 'fumadocs-ui/components/codeblock.rsc';
import Link from 'next/link';
import { Copy } from '@/components/copy';
import { Curve } from '@/components/figures/curve';
import { EngineTimes } from '@/components/figures/engine-times';
import { Example, Tagged } from '@/components/figures/example';
import { FrameworkChoice, Frameworks, Install } from '@/components/figures/frameworks';
import { Garbage } from '@/components/figures/garbage';
import { Tuning } from '@/components/figures/tuning';
import { LastWord } from '@/components/word';
import { home } from '@/lib/code-theme';
import { pick } from '@/lib/i18n';
import { sample } from '@/lib/samples';
import { homeTitle, seo, summary, tagline } from '@/lib/seo';
import { packageName, released, repository, site } from '@/lib/shared';

const guide = 'https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices';

export async function generateMetadata({ params }: PageProps<'/[lang]'>): Promise<Metadata> {
  const { lang } = await params;
  const title = homeTitle(lang);
  return { title: { absolute: title }, ...seo(lang, { title, description: pick(lang, summary) }) };
}

export default async function Page({ params }: PageProps<'/[lang]'>) {
  const { lang } = await params;
  const t = (en: string, zh: string) => pick(lang, { en, zh });
  return (
    <main className="home">
      <FrameworkChoice>
        <section className="hero">
          <div className="hero-text">
            <h1>
              {lang === 'zh'
                // A line must not break inside a word.
                ? tagline.zh.map((text) => <span key={text} className="inline-block">{text}</span>)
                : tagline.en.join(' ')}
            </h1>
            <p>
              {t(
                'Long reports, large tables and code stay smooth from the first word to the last, because each update handles only the new text.',
                '每次只处理新增的内容，所以速度快。长报告、大表格、整段代码，从第一个字到最后一个字都流畅。',
              )}
            </p>
            {released && (
              <Install
                label={t('Framework', '框架')}
                items={frameworks.map(({ short, id }) => ({ name: short, package: `@deltadown/${id}` }))}
                copy={t('Copy', '复制')}
                copied={t('Copied', '已复制')}
              />
            )}
            <div className="hero-links">
              <Link href={`/${lang}/docs/quick-start`}>{t('Quick start', '快速上手')}<svg viewBox="0 0 16 16" aria-hidden><path d="M2.5 8h11M9 3.5 13.5 8 9 12.5" /></svg></Link>
              <Copy text={prompt(lang)} label={t('Copy prompt for your agent', '复制接入提示词')} copied={t('Copied', '已复制')} />
            </div>
          </div>
          <Curve locale={lang} more={<Link href={`/${lang}/docs/benchmarks`}>{t('How we measured', '怎么测的')}</Link>} />
        </section>

        <section className="home-part home-ink dark">
          <Lead title={t('AI-native: your model can use your components', 'AI 原生，让模型直接用上你的组件')}>
            {t(
              'An answer can be more than text. Ask about the weather, and the answer can show your weather card. A place can open your map. The model writes a simple tag, and your component appears while the answer streams. It is ',
              '问天气，就显示天气卡片；提到地点，就能点开地图。模型只要在回答里写一个简单的标签，你的组件就会随着文字一起出现。',
            )}
            <a href={guide}>{t('a format Claude’s prompting guide suggests', 'Claude 官方提示词指南也推荐使用标签')}</a>{t('.', '。')}
          </Lead>
          <Example
            text={sample('trip', lang)}
            words={{
              writes: t('AI writes', 'AI 输出'),
              format: t('Markdown and tags', 'Markdown + 标签'),
              renders: t('deltadown renders', 'deltadown 渲染'),
              parts: t('with your components', '显示成你的组件'),
              question: t('Plan three days in Kyoto for me, Friday to Sunday.', '周五到周日去杭州，帮我排一份三天的计划。'),
              remind: t('Remind me', '提醒我'),
              play: t('Play', '播放'),
              pause: t('Pause', '暂停'),
              again: t('Play again', '再看一次'),
            }}
          />
          <h3 className="home-setup-title">{t('Add your own component in two steps', '两步接入你自己的组件')}</h3>
          <ol className="home-setup">
            <li>
              <h4>{t('Describe your components to the model', '向模型介绍你的组件')}</h4>
              <p>{t('In your system prompt, say what each tag is for and show an example.', '在系统提示词里，说明每个标签的用途，再给一个例子。')}</p>
              <div className="home-code">
                <span>{t('System prompt', '系统提示词')}</span>
                <pre>
                  <Tagged text={t(systemPrompt.en, systemPrompt.zh)} />
                </pre>
              </div>
            </li>
            <li>
              <h4>{t('Choose what the tag looks like', '把标签换成组件')}</h4>
              <p>{t('Give each tag one of your React components.', '指定每个标签对应哪个 React 组件。')}</p>
              <div className="home-code"><Code lang="tsx" title="Answer.tsx" code={tagCode} /></div>
            </li>
          </ol>
          <p className="mt-8"><More href={`/${lang}/docs/tags`}>{t('How tags work', '了解标签的用法')}</More></p>
        </section>

        <section className="home-part">
          <Lead title={t('For React and React Native', '支持 React 和 React Native')}>
            {t(
              'React has ready-made styles and buttons. React Native draws the answer with native components, in light and dark. Other frameworks have packages too, some of them still in beta.',
              'React 有现成的样式和按钮。React Native 用原生组件显示回答，深色浅色都支持。其他框架也有各自的包，部分还在 Beta 阶段。',
            )}
          </Lead>
          <Frameworks
            label={t('Framework', '框架')}
            items={frameworks.map(({ name, file, title, language, beta }) => ({
              name,
              beta,
              code: <Code lang={language} title={title} code={readFileSync(join(process.cwd(), 'samples/frameworks', file), 'utf8').trimEnd()} />,
            }))}
          />
          <p className="mt-6"><More href={`/${lang}/docs/frameworks`}>{t('React Native and all frameworks', 'React Native 和所有框架的用法')}</More></p>
        </section>

        <section className="home-part pt-0!">
          <Lead title={t('Tuned for JavaScript engines', '为 JavaScript 引擎专门优化')}>
            {t(
              'Many parsers read the whole answer again for every few new words. The memory they use and throw away has to be cleaned up, and that can make the page stutter. deltadown leaves almost nothing to clean up.',
              '回答每多几个字，很多解析器就把全文重读一遍，留下一堆用完就扔的内存。浏览器得停下来清理，页面就可能卡一下。deltadown 几乎不留要清理的东西。',
            )}
          </Lead>
          <Garbage locale={lang} more={<Link href={`/${lang}/docs/benchmarks#parsers`}>{t('Compare more parsers', '查看更多解析器')}</Link>} />
          <Tuning locale={lang} />
          <h3 className="home-setup-title">{t('One update, in the browser and in an app', '同一次更新，在各个平台上快多少')}</h3>
          <EngineTimes locale={lang} />
        </section>
      </FrameworkChoice>

      <footer className="home-foot">
        <LastWord />
        <div>
          <span>MIT © 2026 Alex Yang</span>
          <span className="flex gap-7">
            <Link href={`/${lang}/docs`}>{t('Docs', '文档')}</Link>
            {released && <a href={repository}>GitHub</a>}
            {released && <a href={`${repository}/blob/main/LICENSE`}>{t('License', '许可证')}</a>}
          </span>
        </div>
      </footer>
    </main>
  );
}

const frameworks: { name: string; short: string; id: string; file: string; title: string; language: string; beta?: boolean }[] = [
  { name: 'React', short: 'React', id: 'react', file: 'react.tsx', title: 'Answer.tsx', language: 'tsx' },
  { name: 'React Native', short: 'React Native', id: 'react-native', file: 'react-native.tsx', title: 'Answer.tsx', language: 'tsx' },
  { name: 'Vanilla JavaScript', short: 'JavaScript', id: 'dom', file: 'vanilla.ts', title: 'answer.ts', language: 'ts' },
  { name: 'Vue', short: 'Vue', id: 'vue', file: 'vue.vue', title: 'Answer.vue', language: 'vue', beta: true },
  { name: 'Svelte', short: 'Svelte', id: 'svelte', file: 'svelte.svelte', title: 'Answer.svelte', language: 'svelte', beta: true },
  { name: 'Solid', short: 'Solid', id: 'solid', file: 'solid.tsx', title: 'Answer.tsx', language: 'tsx', beta: true },
  { name: 'Angular', short: 'Angular', id: 'angular', file: 'angular.ts', title: 'answer.ts', language: 'ts', beta: true },
];

/** Says why, names each tag and gives an example, as the prompting guide of Claude suggests. */
const systemPrompt = {
  en: `<ui_components>
Your answer appears in an app that turns these tags into interactive components. Use them so that readers can check the weather or open a map without leaving the chat.

- <weather day="Saturday" sky="sun">22°</weather>
  The forecast for one day. sky is "sun" or "rain".
- <place>Kiyomizu-dera</place>
  The name of a place that readers can visit.

Write the tags inside your normal Markdown.
</ui_components>

<example>
Saturday is dry, so stay outside: <weather day="Saturday" sky="sun">22°</weather>

Start at <place>Kiyomizu-dera</place> before 9, while it is quiet.
</example>`,
  zh: `<ui_components>
你的回答会显示在一个应用里，下面的标签会变成可以操作的组件。请用这些标签，让用户不离开对话就能看天气、打开地图。

- <weather day="周六" sky="sun">22°</weather>
  某一天的天气。sky 填 "sun" 或 "rain"。
- <place>西湖</place>
  用户可以去的地点，只写名称。

标签直接写在正常的 Markdown 里。
</ui_components>

<example>
周六不下雨，适合在户外：<weather day="周六" sky="sun">22°</weather>

早上 9 点前到<place>西湖</place>，人少。
</example>`,
};

const tagCode = `import { Markdown, type TagProps } from '@deltadown/react';

const WeatherCard = ({ text, attributes }: TagProps) => (
  <div className={attributes.sky}>
    {attributes.day} <b>{text}</b>
  </div>
);
const MapLink = ({ text }: TagProps) => (
  <a href={'/map?place=' + encodeURIComponent(text)}>{text}</a>
);

export const Answer = ({ answer }: { answer: string }) => (
  <Markdown
    options={{ tags: { weather: { attributes: ['day', 'sky'] } } }}
    tags={{ weather: WeatherCard, place: MapLink }}
  >
    {answer}
  </Markdown>
);`;

const prompt = (locale: string) => {
  const page = `${site}/llms.mdx/${locale}/docs/agents.md`;
  return pick(locale, {
    en: `Use ${packageName} for the streaming Markdown in this project. Follow the steps on this page, and tell me what changed: ${page}`,
    zh: `请把这个项目里的流式 Markdown 渲染换成 ${packageName}。按照这个页面的步骤操作，完成后告诉我改了哪些地方：${page}`,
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

const Code = ({ title, ...props }: { lang: string; code: string; title?: string }) => (
  <ServerCodeBlock {...props} themes={{ light: home, dark: home }} codeblock={{ className: 'my-0', title }} />
);
