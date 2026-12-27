'use client';
import { Markdown } from '@deltadown/react';
import type { MarkdownOptions } from 'deltadown';
import { useEffect, useRef, useState } from 'react';
import { flushSync } from 'react-dom';
import { digits } from '@/lib/format';
import { pick } from '@/lib/i18n';
import { must } from '@/lib/must';
import { tags } from './tags';

const options: MarkdownOptions = {
  tags: { stock: {}, reference: { attributes: ['url'] }, file: { attributes: ['line'] } },
  cjkEmphasis: true,
};
const step = 3;

/** An answer that arrives once when it comes into view, with the time that one update takes here. */
export function AnswerCard({ text, locale }: { text: string; locale: string }) {
  const [end, setEnd] = useState(text.length);
  const [round, setRound] = useState(0);
  const [average, setAverage] = useState<number>();
  const cardRef = useRef<HTMLDivElement>(null);
  const updates = Math.ceil(end / step);

  useEffect(() => {
    if (!round && matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    let timer = 0;
    const observer = new IntersectionObserver(
      ([entry]) => {
        if (!entry?.isIntersecting) return;
        observer.disconnect();
        let at = 0;
        let spent = 0;
        const next = () => {
          at = Math.min(at + step, text.length);
          const start = performance.now();
          // eslint-disable-next-line @eslint-react/dom-no-flush-sync -- The time of each update is measured.
          flushSync(() => { setEnd(at); });
          spent += performance.now() - start;
          if (at < text.length) timer = window.setTimeout(next, 28);
          else setAverage(spent / Math.ceil(text.length / step));
        };
        timer = window.setTimeout(next, 200);
      },
      { threshold: 0.3 },
    );
    observer.observe(must(cardRef.current));
    return () => {
      observer.disconnect();
      clearTimeout(timer);
    };
  }, [text, round]);

  return (
    <div ref={cardRef} className="answer-card">
      <div>
        <div className="answer invisible" aria-hidden inert><Markdown options={options} tags={tags}>{text}</Markdown></div>
        <div className="answer"><Markdown options={options} tags={tags} parseIncompleteMarkdown={end < text.length}>{text.slice(0, end)}</Markdown></div>
      </div>
      <footer>
        <span>
          {average === undefined
            ? pick(locale, { en: `update ${String(updates)}`, zh: `第 ${String(updates)} 次更新` })
            : pick(locale, { en: `${digits(average)} ms per update, on your device`, zh: `在你的设备上，每次更新 ${digits(average)} ms` })}
        </span>
        <button type="button" className="race-again" onClick={() => { setAverage(undefined); setRound((n) => n + 1); }}>
          {pick(locale, { en: 'Replay', zh: '重放' })}
        </button>
      </footer>
    </div>
  );
}
