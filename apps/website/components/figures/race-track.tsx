'use client';
import { must } from '@/lib/must';
import { type CSSProperties, useEffect, useRef, useState } from 'react';
import { digits } from '@/lib/format';
import { pick } from '@/lib/i18n';
import { type Race, racers, times } from '@/lib/race';
import type { TextName } from '@/lib/results';

/** Short races are slowed down, so that the slowest one takes a second or two. */
const slower = (longest: number) => [50, 20, 10, 5, 2].find((n) => longest * n <= 2500) ?? 1;

export function RaceTrack({
  locale,
  names,
  races,
  step,
  size,
  machine,
}: {
  locale: string;
  names: string[];
  races: Race[];
  step: number;
  /** What the run on this device has to load first, in kilobytes. */
  size: number;
  /** Where our results come from. */
  machine: string;
}) {
  const t = (en: string, zh: string) => pick(locale, { en, zh });
  const space = t(' ', '');
  const [text, setText] = useState<TextName>('table');
  const [round, setRound] = useState(0);
  /** What was measured on this device, for each text. The last one may still grow. */
  const [here, setHere] = useState<Partial<Record<TextName, number[]>>>({});
  const [running, setRunning] = useState<AbortController>();
  const [failed, setFailed] = useState(false);
  const figureRef = useRef<HTMLElement>(null);

  // Below the first screen nobody has seen the race yet. Start it again on arrival.
  useEffect(() => {
    let away = false;
    const observer = new IntersectionObserver(
      ([entry]) => {
        if (!entry?.isIntersecting) away = true;
        else {
          if (away) setRound((n) => n + 1);
          observer.disconnect();
        }
      },
      { threshold: 0.25 },
    );
    observer.observe(must(figureRef.current));
    return () => { observer.disconnect(); };
  }, []);
  useEffect(() => () => running?.abort(), [running]);

  const race = must(races.find(({ id }) => id === text));
  // The fastest one comes first. The order stays the same while a run on this device adds its own.
  const order = racers.map((id, i) => ({ id, i })).sort((a, b) => (race.totals[a.i] ?? 0) - (race.totals[b.i] ?? 0));
  const mine = here[text];
  const totals = mine ?? race.totals;
  const longest = Math.max(...totals);
  const slow = slower(longest);

  const choose = (id: TextName) => {
    running?.abort();
    setText(id);
    setRound((n) => n + 1);
  };

  async function start() {
    const controller = new AbortController();
    const show = (values: number[] | undefined) => { setHere((all) => ({ ...all, [text]: values })); };
    const values: number[] = [];
    setRunning(controller);
    setFailed(false);
    try {
      const { run } = await import('./race-run');
      await run(racers, text, step, controller.signal, (library, ms) => {
        values[library] = ms;
        show([...values]);
      });
    } catch (error) {
      show(undefined);
      if (!controller.signal.aborted) {
        console.error(error);
        setFailed(true);
      }
    } finally {
      setRunning(undefined);
    }
  }

  return (
    <figure ref={figureRef} className="race not-prose">
      <fieldset className="race-choices">
        <legend className="sr-only">{t('Text', '文字')}</legend>
        {races.map(({ id, label, totals }) => (
          <label key={id} className="race-choice">
            <input type="radio" name="race" className="sr-only" checked={id === text} onChange={() => { choose(id); }} />
            <span>{label}</span>
            <span className="race-times">{Math.round(times(here[id] && !(running && id === text) ? here[id] : totals))}×</span>
          </label>
        ))}
      </fieldset>

      <dl key={mine ? text : round} className="race-rows" data-play={mine ? undefined : ''}>
        {order.map(({ id, i }) => (
          <div key={id} className="race-row" data-library={id}>
            <dt>{names[i]}</dt>
            <dd
              style={
                {
                  '--part': (totals[i] ?? 0) / longest,
                  '--time': `${String((totals[i] ?? 0) * slow)}ms`,
                } as CSSProperties
              }
            >
              <i aria-hidden className="race-bar" />
              <span className="race-ms">{totals[i] === undefined ? '…' : `${digits(totals[i])} ms`}</span>
            </dd>
          </div>
        ))}
      </dl>

      <div className="mt-7 flex flex-wrap items-baseline gap-x-6 gap-y-3 text-sm">
        {!mine && !running && (
          <>
            <button type="button" className="race-again" onClick={() => { setRound((n) => n + 1); }}>{t('Play again', '再放一次')}</button>
            <span className="text-fd-muted-foreground motion-reduce:hidden">
              {slow === 1 ? t('In real time', '真实速度') : t(`${String(slow)} times slower than real time`, `放慢 ${String(slow)} 倍`)}
            </span>
          </>
        )}
        {running && <span>{t('Running on this device', '正在这台设备上跑')}</span>}
        {mine && !running && (
          <>
            <span>{t('Measured on this device just now', '刚才在这台设备上测的')}</span>
            <button type="button" className="race-again" onClick={() => { setHere((all) => ({ ...all, [text]: undefined })); }}>
              {t('Show our results', '看我们测的')}
            </button>
          </>
        )}
        <button
          type="button"
          className="race-here sm:ms-auto"
          onClick={() => {
            if (running) running.abort();
            else void start();
          }}
        >
          {running ? t('Stop', '停止') : mine ? t('Run it again', '再跑一遍') : t('Run it on this device', '在这台设备上跑一遍')}
        </button>
      </div>
      <p aria-live="polite" className="text-sm text-fd-muted-foreground">
        {failed && t('That did not work. The console has the reason.', '没有跑成，原因在控制台里。')}
      </p>
      <figcaption className="mt-5 max-w-[75ch] text-sm leading-relaxed text-fd-muted-foreground">
        {t(
          `Every ${String(step)} characters the page is updated once. A bar adds up all updates, each from the text to the DOM.`,
          `每来 ${String(step)} 个字符，页面更新一次。条长是所有更新加起来的时间，每次都从拿到文字算到写进 DOM。`,
        )}
        {space}
        {mine || running
          ? process.env.NODE_ENV !== 'production' &&
            t('This page is a development build, in which React is slower for all.', '这个页面是开发版，React 对谁都更慢。')
          : `${machine}${space}${t(
              `Running it on this device loads the four libraries first, about ${String(size)} kB.`,
              `在这台设备上跑，会先下载这四个库，约 ${String(size)} kB。`,
            )}`}
      </figcaption>
    </figure>
  );
}
