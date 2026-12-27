'use client';
import { must } from '@/lib/must';
import { Markdown } from '@deltadown/react';
import { createIncrementalLexer, createMarkdownExtension, type MarkdownOptions } from 'deltadown';
import { Marked } from 'marked';
import { type ReactNode, useEffect, useId, useMemo, useRef, useState } from 'react';
import { cn } from '@/lib/cn';
import { equal } from '@/lib/equal';
import { count } from '@/lib/format';
import { grammar } from '@/lib/grammar';
import { pick } from '@/lib/i18n';
import { pieces, record, units, type Write } from '@/lib/record';
import { tags } from './tags';
import { rows, Tree } from './tree';

export interface LabSample {
  id: string;
  label: string;
  text: string;
  /** Characters per write. */
  size: number;
  /** Uses the grammar with tags and the rules for Chinese text. */
  grammar?: boolean;
}

const plain: MarkdownOptions = {};
const sizes = [4, 8, 16, 64];
const still = () => matchMedia('(prefers-reduced-motion: reduce)').matches;

/** Streams a text through the library in the browser, one write at a time. */
export function Lab({
  samples,
  locale,
  editable,
  view: firstView = 'answer',
  className = 'h-[25rem]',
}: {
  samples: LabSample[];
  locale: string;
  editable?: boolean;
  view?: 'answer' | 'tokens';
  className?: string;
}) {
  const [picked, setPicked] = useState(0);
  const sample = must(samples[picked]);
  const [size, setSize] = useState(sample.size);
  const [own, setOwn] = useState<string>();
  const [options, setOptions] = useState(sample.grammar ? grammar : plain);
  const [view, setView] = useState(firstView);
  const text = own ?? sample.text;

  const writes = useMemo(() => record(pieces(text, size), options), [text, size, options]);
  const [step, setStep] = useState(Infinity);
  const at = Math.min(step, writes.length - 1);
  const write: Write = writes[at] ?? { start: 0, end: 0, read: [] };
  const source = text.slice(0, write.end);

  const stream = useMemo(() => createIncrementalLexer(options), [options]);
  const { tokens, before } = useMemo(() => {
    // `update` takes a whole text, so the reader can also go back.
    const before = new Set(rows(stream.update(text.slice(0, writes[at - 1]?.end ?? 0))).map((row) => row.token));
    return { before, tokens: stream.update(source) };
  }, [stream, text, writes, at, source]);
  const fresh = useMemo(() => new Marked(options === plain ? {} : createMarkdownExtension(options)), [options]);
  const same = useMemo(() => equal([...tokens], [...fresh.lexer(source)]), [tokens, fresh, source]);

  // Play once when the figure comes into view.
  const rootRef = useRef<HTMLElement>(null);
  const [started, setStarted] = useState(false);
  const playing = started && at < writes.length - 1;
  useEffect(() => {
    if (editable || still()) return;
    // eslint-disable-next-line react-hooks/set-state-in-effect -- Only the browser knows whether to play.
    setStep(0);
    const seen = new IntersectionObserver(
      ([entry]) => {
        if (!entry?.isIntersecting) return;
        setStarted(true);
        seen.disconnect();
      },
      { threshold: 0.4 },
    );
    seen.observe(must(rootRef.current));
    return () => { seen.disconnect(); };
  }, [editable]);
  useEffect(() => {
    if (!playing) return;
    const timer = setTimeout(() => {
      setStep(at + 1);
      if (at + 1 >= writes.length - 1) setStarted(false);
    }, Math.max(16, Math.min(60, 6000 / writes.length)));
    return () => { clearTimeout(timer); };
  }, [playing, at, writes.length]);

  // Follow the end of the text, as a chat does.
  const panes = [useRef<HTMLDivElement>(null), useRef<HTMLDivElement>(null)] as const;
  const [left, right] = panes;
  useEffect(() => {
    if (step === Infinity) return;
    for (const { current } of [left, right]) if (current) current.scrollTop = current.scrollHeight;
  }, [step, view, left, right]);

  const id = useId();
  const t = (en: string, zh: string) => pick(locale, { en, zh });
  const choose = (next: number) => {
    const sample = must(samples[next]);
    setPicked(next);
    setOwn(undefined);
    setSize(sample.size);
    setOptions(sample.grammar ? grammar : plain);
    setStep(still() ? Infinity : 0);
    setStarted(!still());
  };
  const toggle = () => {
    if (playing) { setStarted(false); return; }
    if (at >= writes.length - 1) setStep(0);
    setStarted(true);
  };

  return (
    <figure ref={rootRef} className="lab not-prose">
      <div className="flex flex-wrap items-center justify-between gap-x-8 gap-y-3 border-b pb-3">
        {samples.length > 1 ? (
          <Choice name={`${id}-sample`} label={t('Text', '文本')} value={own === undefined ? picked : -1} onChange={choose}
            options={samples.map(({ label }, i) => [i, label])} />
        ) : (
          <span className="text-xs font-medium">{sample.label}</span>
        )}
        <Choice name={`${id}-size`} label={t('Characters per write', '每次写入的字符数')} value={size}
          onChange={(next) => { setSize(next); setStep(Infinity); setStarted(false); }}
          options={sizes.map((n) => [n, n])} show />
        {editable && <Switches label={t('Options', '选项')} options={options} onChange={setOptions} />}
      </div>

      <div className={cn('grid grid-rows-[2fr_3fr] md:grid-cols-2 md:grid-rows-1', className)}>
        <div ref={left} className="lab-pane border-b md:border-e md:border-b-0 md:pe-6">
          {editable && step === Infinity ? (
            <textarea aria-label={t('Markdown', 'Markdown')} value={text} spellCheck={false}
              onChange={(event) => { setOwn(event.target.value); }}
              className="block size-full resize-none bg-transparent font-mono text-[0.8125rem] leading-6 outline-none" />
          ) : (
            <pre className="font-mono text-[0.8125rem] leading-6 whitespace-pre-wrap text-fd-muted-foreground wrap-anywhere">
              <Source text={source} read={write.read} />
            </pre>
          )}
        </div>
        <div ref={right} className="lab-pane md:ps-6">
          {view === 'answer' ? (
            <div className="answer"><Markdown options={options} tags={options.tags && tags}>{source}</Markdown></div>
          ) : (
            <Tree list={rows(tokens)} before={before} />
          )}
        </div>
      </div>

      <div className="flex items-center gap-4 border-y py-2.5">
        <button type="button" onClick={toggle} aria-label={playing ? t('Pause', '暂停') : t('Play', '播放')}
          className="-m-1.5 p-1.5 hover:text-fd-muted-foreground">
          <svg viewBox="0 0 16 16" fill="currentColor" aria-hidden className="size-4">
            {playing ? <path d="M3.5 2.5h3v11h-3zM9.5 2.5h3v11h-3z" /> : <path d="m4 2 9.5 6L4 14z" />}
          </svg>
        </button>
        <input type="range" min={0} max={Math.max(0, writes.length - 1)} value={at} className="lab-scrub"
          aria-label={t('Write', '第几次写入')}
          onChange={(event) => { setStarted(false); setStep(Number(event.target.value)); }} />
        <span className="shrink-0 text-xs text-fd-muted-foreground tabular-nums">
          {t(`write ${String(at + 1)} of ${String(writes.length)}`, `第 ${String(at + 1)} 次，共 ${String(writes.length)} 次`)}
        </span>
        <Choice name={`${id}-view`} label={t('Show', '显示')} value={view} onChange={setView}
          options={[['answer', t('Answer', '渲染结果')], ['tokens', 'Tokens']]} />
      </div>

      <figcaption className="flex flex-wrap items-baseline gap-x-8 gap-y-1.5 pt-3 text-sm text-fd-muted-foreground tabular-nums">
        <span>
          {t('Starting over, Marked reads ', '从头解析，Marked 要读 ')}<b>{count(write.end)}</b>
        </span>
        <span>
          <mark>{t('New text, and what Marked reads again', '新到的字，加上 Marked 重读的')}</mark> <b>{count(units(write))}</b>
        </span>
        <span className="sm:ms-auto">
          {same ? t('Same tokens as a fresh parse', '和从头解析的结果一致') : t('Different from a fresh parse', '和从头解析的结果不同')}
        </span>
      </figcaption>
    </figure>
  );
}

function Source({ text, read }: { text: string; read: Write['read'] }) {
  const parts: ReactNode[] = [];
  let done = 0;
  for (const [from, to] of read) {
    parts.push(text.slice(done, from), <mark key={from}>{text.slice(from, to)}</mark>);
    done = to;
  }
  return <>{parts}{text.slice(done)}</>;
}

/** The grammar, one switch per option. A switch is on when the option is not at its default. */
function Switches({ label, options, onChange }: {
  label: string;
  options: MarkdownOptions;
  onChange: (options: MarkdownOptions) => void;
}) {
  const names = ['tags', 'cjkEmphasis', 'singleTilde', 'cjkUrlBoundary'] as const;
  return (
    <fieldset className="flex basis-full flex-wrap items-baseline gap-x-6 gap-y-2 font-mono text-xs">
      <legend className="sr-only">{label}</legend>
      {names.map((name) => (
        <label key={name} className="lab-switch">
          <input type="checkbox" checked={name in options}
            onChange={({ target }) => {
              const rest = Object.fromEntries(Object.entries(options).filter(([key]) => key !== name));
              onChange(target.checked ? { ...rest, [name]: grammar[name] } : rest);
            }} />
          {name === 'tags' ? 'tags: stock, reference' : `${name}: ${String(grammar[name])}`}
        </label>
      ))}
    </fieldset>
  );
}

function Choice<T extends string | number>({
  name, label, value, options, show, onChange,
}: {
  name: string;
  label: string;
  value: T;
  options: [T, ReactNode][];
  show?: boolean;
  onChange: (value: T) => void;
}) {
  return (
    <fieldset className="flex min-w-0 flex-wrap items-baseline gap-x-4 gap-y-2 text-xs">
      <legend className="sr-only">{label}</legend>
      {show && <span aria-hidden className="text-fd-muted-foreground">{label}</span>}
      {options.map(([option, text]) => (
        <label key={option} className="lab-choice">
          <input type="radio" name={name} checked={option === value} onChange={() => { onChange(option); }} className="sr-only" />
          {text}
        </label>
      ))}
    </fieldset>
  );
}
