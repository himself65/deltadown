import type { ReactNode } from 'react';
import plans from '@/data/plan.json';
import { pick } from '@/lib/i18n';
import { must } from '@/lib/must';
import { type Library, memory, story } from '@/lib/results';
import { CurveChart } from './curve-chart';

const libraries: [Library, string][] = [
  ['deltadown-styled', 'deltadown'],
  ['markdown-to-jsx', 'markdown-to-jsx'],
  ['streamdown', 'Streamdown'],
  ['react-markdown', 'react-markdown'],
];

/** A long answer while it is written, and what each of its updates costs. */
export function Curve({ locale, more }: { locale: string; more: ReactNode }) {
  const t = (en: string, zh: string) => pick(locale, { en, zh });
  const { about } = story;
  const answer = t('en', 'zh');
  return (
    <CurveChart
      answer={pick(locale, plans)}
      step={about.step}
      lines={libraries.map(([library, name]) => ({
        name,
        times: must(story.results.find((result) => result.library === library && result.locale === answer)).times,
        memory: must(memory.results.find((result) => result.library === library && result.locale === answer)).line,
      }))}
      text={{
        chart: t('CPU time for the whole answer', '整份回答的 CPU 时间'),
        same: t('The chart measures this answer', '上图测的，就是这份回答'),
        question: t('I want to open a small café. Write me a complete plan.', '我想开一家咖啡馆，帮我写一份完整的计划。'),
        screen: t('120 Hz screen', '120 Hz 屏幕'),
        frame: t('one frame, 8.3 ms', '一帧 8.3 ms'),
        time: t('CPU time', 'CPU 时间'),
        memory: t('Allocated', '内存分配'),
        skip: t('Skip to the result', '直接看结果'),
        play: t('Play', '播放'),
        pause: t('Pause', '暂停'),
        again: t('Play again', '再看一次'),
      }}
      note={more}
    />
  );
}
