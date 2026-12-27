'use client';
import { useCallback, useEffect, useRef, useState } from 'react';
import { digits } from '@/lib/format';
import { pick } from '@/lib/i18n';
import { must } from '@/lib/must';
import type { Library, TextName } from '@/lib/results';
import type { Progress } from './duel-run';

const ours = 'deltadown-styled';
type State = 'waiting' | 'loading' | 'running' | 'done' | 'failed';
const nothing: [Progress, Progress] = [{ ms: 0, part: 0 }, { ms: 0, part: 0 }];

/** Two libraries draw the same text with the same time to work, in this browser. */
export function Duel({
  locale,
  texts,
  others,
  name,
}: {
  locale: string;
  texts: { id: TextName; label: string }[];
  others: { id: Library; name: string }[];
  /** How our component is called. */
  name: string;
}) {
  const t = (en: string, zh: string) => pick(locale, { en, zh });
  const [text, setText] = useState<TextName>('table');
  const [other, setOther] = useState<Library>('streamdown');
  const [state, setState] = useState<State>('waiting');
  const [progress, setProgress] = useState(nothing);
  /** How far the slower one was when the faster one had finished. */
  const [gap, setGap] = useState<{ winner: 0 | 1; part: number }>();
  const figureRef = useRef<HTMLElement>(null);
  const leftRef = useRef<HTMLDivElement>(null);
  const rightRef = useRef<HTMLDivElement>(null);
  const controllerRef = useRef<AbortController>(undefined);

  const run = useCallback(
    async (text: TextName, other: Library) => {
      controllerRef.current?.abort();
      const controller = new AbortController();
      controllerRef.current = controller;
      setState('loading');
      setProgress(nothing);
      setGap(undefined);
      // Every run draws into elements of its own.
      const place = (pane: HTMLElement | null) => {
        const box = document.createElement('div');
        box.className = 'answer';
        must(pane).replaceChildren(box);
        return box;
      };
      const boxes: [HTMLElement, HTMLElement] = [place(leftRef.current), place(rightRef.current)];
      try {
        const { duel } = await import('./duel-run');
        const latest: [Progress, Progress] = [...nothing];
        let over = false;
        await duel([ours, other], text, boxes, controller.signal, (side, now) => {
          latest[side] = now;
          if (side === 0) return;
          setState('running');
          setProgress([...latest]);
          if (over || latest.every(({ part }) => part < 1)) return;
          over = true;
          const winner = latest[0].part === 1 ? 0 : 1;
          setGap({ winner, part: latest[winner === 0 ? 1 : 0].part });
        });
        setState('done');
      } catch (error) {
        if (controller.signal.aborted) return;
        console.error(error);
        setState('failed');
      }
    },
    [leftRef, rightRef],
  );

  // Start when the figure comes into view. With reduced motion, the reader starts it.
  useEffect(() => {
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    const observer = new IntersectionObserver(
      ([entry]) => {
        if (!entry?.isIntersecting) return;
        observer.disconnect();
        void run('table', 'streamdown');
      },
      { threshold: 0.35 },
    );
    observer.observe(must(figureRef.current));
    return () => { observer.disconnect(); };
  }, [run]);
  useEffect(() => () => controllerRef.current?.abort(), []);

  const names = [name, must(others.find(({ id }) => id === other)).name] as const;
  const percent = (part: number) => `${String(Math.floor(part * 100))}%`;
  return (
    <figure ref={figureRef} className="duel not-prose" data-state={state}>
      <div className="flex flex-wrap items-baseline justify-between gap-x-10 gap-y-3 pb-5 text-sm">
        <Options label={t('Text', '文字')} name="duel-text" value={text} options={texts.map(({ id, label }) => [id, label])}
          onChange={(next) => { setText(next); void run(next, other); }} />
        <Options label={t('Next to', '对手')} name="duel-other" value={other} options={others.map(({ id, name }) => [id, name])}
          onChange={(next) => { setOther(next); void run(text, next); }} />
      </div>
      <div className="grid gap-5 md:grid-cols-2">
        {names.map((name, side) => {
          const { ms, part } = must(progress[side]);
          return (
            <section key={name} className="duel-side" data-ours={side === 0 || undefined} aria-label={name}>
              <header>
                <span className="font-medium">{name}</span>
                <span className="duel-clock">{state === 'waiting' || state === 'loading' ? '–' : `${digits(ms)} ms`}</span>
              </header>
              <div className="duel-bar" aria-hidden><i style={{ transform: `scaleX(${String(part)})` }} /></div>
              <div ref={side === 0 ? leftRef : rightRef} className="duel-pane" inert />
            </section>
          );
        })}
      </div>
      <div className="mt-8 flex flex-wrap items-baseline justify-between gap-x-10 gap-y-4">
        <p aria-live="polite" className="min-h-10 text-2xl font-semibold tracking-tight tabular-nums sm:text-3xl">
          {state === 'loading' && t('Loading both libraries…', '正在加载两个库…')}
          {state === 'failed' && t('That did not work. The console has the reason.', '没有跑成，原因在控制台里。')}
          {gap
            ? t(
                `When ${names[gap.winner]} was done, ${names[gap.winner === 0 ? 1 : 0]} was at ${percent(gap.part)}.`,
                `${names[gap.winner]} 画完的时候，${names[gap.winner === 0 ? 1 : 0]} 才到 ${percent(gap.part)}。`,
              )
            : state === 'running' && t('Slow motion', '慢动作')}
        </p>
        <button type="button" className="race-here" disabled={state === 'loading'} onClick={() => { void run(text, other); }}>
          {state === 'waiting' ? t('Start', '开始') : t('Again', '再来一次')}
        </button>
      </div>
      <figcaption className="mt-3 max-w-[75ch] text-sm leading-relaxed text-fd-muted-foreground">
        {t(
          'Real components, drawn on your device right now. Both get 24 more characters with every update and the same time to work. It plays in slow motion until one is done, then the other continues at full speed. The clocks count only the work of each library. One update at a time costs more than many in a row, so these times are higher than in the chart above.',
          '两边都是真实的组件，现在就在你的设备上画。每次更新多给 24 个字符，两边的计算时间一样多。先用慢动作放，等一边画完，另一边再全速跑完。计时只算各自干活的时间。隔一会儿更新一次比连续更新更费时间，所以这里的数字比上面的图大。',
        )}
      </figcaption>
    </figure>
  );
}

function Options<T extends string>({ label, name, value, options, onChange }: {
  label: string;
  name: string;
  value: T;
  options: (readonly [T, string])[];
  onChange: (value: T) => void;
}) {
  return (
    <fieldset className="flex flex-wrap items-baseline gap-x-5 gap-y-1.5">
      <legend className="sr-only">{label}</legend>
      <span aria-hidden className="text-fd-muted-foreground">{label}</span>
      {options.map(([id, text]) => (
        <label key={id} className="lab-choice">
          <input type="radio" name={name} className="sr-only" checked={id === value} onChange={() => { onChange(id); }} />
          {text}
        </label>
      ))}
    </fieldset>
  );
}
