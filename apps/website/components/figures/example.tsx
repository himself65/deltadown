'use client';
import { Markdown, type TagProps } from '@deltadown/react';
import type { MarkdownOptions } from 'deltadown';
import { type ComponentType, createContext, use, useEffect, useRef, useState } from 'react';
import { must } from '@/lib/must';
import { still } from '@/lib/still';

const options: MarkdownOptions = {
  tags: { weather: { attributes: ['day', 'sky'] }, remind: { attributes: ['time'] } },
  cjkEmphasis: true,
};
const step = 4;

const RemindContext = createContext('');

function Remind({ text, attributes: { time }, done }: TagProps) {
  return (
    <span className="example-remind" data-done={done || undefined}>
      <span>{text}<small>{time}</small></span>
      <b>{use(RemindContext)}</b>
    </span>
  );
}

const tags: Record<string, ComponentType<TagProps>> = {
  weather: ({ text, attributes: { day, sky }, done }) => (
    <span className="example-weather" data-done={done || undefined}>
      <svg viewBox="0 0 32 32" aria-hidden data-sky={sky}>
        {sky === 'rain'
          ? <path d="M10 20a5.5 5.5 0 0 1 .4-11 7 7 0 0 1 13.3 2A4.6 4.6 0 0 1 23 20zM11 24l-1.5 4M17 24l-1.5 4M23 24l-1.5 4" />
          : <path d="M16 10a6 6 0 1 0 0 12 6 6 0 0 0 0-12M16 2v3M16 27v3M2 16h3M27 16h3M6 6l2 2M24 24l2 2M26 6l-2 2M8 24l-2 2" />}
      </svg>
      <span>{day}<b>{text}</b></span>
    </span>
  ),
  place: ({ text, done }) => (
    <span className="example-place" data-done={done || undefined}>
      <svg viewBox="0 0 12 14" aria-hidden><path d="M6 13S1 8.7 1 5.5a5 5 0 0 1 10 0C11 8.7 6 13 6 13M6 4v3" /></svg>
      {text}
    </span>
  ),
  remind: Remind,
};

interface Words { writes: string; format: string; renders: string; parts: string; question: string; remind: string; play: string; pause: string; again: string }

/** What the model writes next to what the library draws from it. It runs while it is in view. */
export function Example({ text, words }: { text: string; words: Words }) {
  const [end, setEnd] = useState(text.length);
  const [playing, setPlaying] = useState(true);
  const [seen, setSeen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);
  const sourceRef = useRef<HTMLDivElement>(null);
  const resultRef = useRef<HTMLDivElement>(null);
  const over = end >= text.length;
  const running = playing && !over;

  useEffect(() => {
    let first = true;
    const observer = new IntersectionObserver(([entry]) => {
      const visible = entry?.isIntersecting ?? false;
      setSeen(visible);
      if (!visible || !first) return;
      first = false;
      if (still()) setPlaying(false);
      else setEnd(0);
    }, { threshold: 0.2 });
    observer.observe(must(rootRef.current));
    return () => { observer.disconnect(); };
  }, []);
  useEffect(() => {
    if (!running || !seen) return;
    const timer = setTimeout(() => { setEnd(Math.min(text.length, end + step)); }, 40);
    return () => { clearTimeout(timer); };
  }, [running, seen, end, text]);

  // Both sides follow the newest text. When it stands still, a reader can scroll.
  useEffect(() => {
    if (!playing || !seen) return;
    for (const { current } of [sourceRef, resultRef]) current?.scrollTo(0, current.scrollHeight);
  }, [playing, seen, end]);

  return (
    <div ref={rootRef} className="example">
      <div className="example-source">
        <header>
          <h3>{words.writes}</h3><span>{words.format}</span>
          <button type="button" onClick={() => {
            if (over) setEnd(0);
            setPlaying(!running);
          }}>{running ? words.pause : over ? words.again : words.play}</button>
        </header>
        <div ref={sourceRef} className="example-scroll" data-running={running || undefined}>
          <pre><Tagged text={text.slice(0, end)} fresh={over ? end : end - step} /></pre>
        </div>
      </div>
      <div className="example-result">
        <header><h3>{words.renders}</h3><span>{words.parts}</span></header>
        <div ref={resultRef} className="example-scroll" data-running={running || undefined}>
          <p className="example-question">{words.question}</p>
          <RemindContext value={words.remind}>
            <div className="answer"><Markdown options={options} tags={tags} parseIncompleteMarkdown={!over}>{text.slice(0, end)}</Markdown></div>
          </RemindContext>
        </div>
      </div>
    </div>
  );
}

/** A text with its tags in color. What comes after `fresh` is marked as new. */
export function Tagged({ text, fresh = text.length }: { text: string; fresh?: number }) {
  let at = 0;
  // The split leaves empty parts around tags. They would have the key of the part after them.
  return text.split(/(<[^>]*>?)/).filter(Boolean).map((part) => {
    const from = at;
    at += part.length;
    const cut = Math.max(0, Math.min(part.length, fresh - from));
    const old = part.slice(0, cut);
    return (
      <span key={from}>
        {part.startsWith('<') ? <i>{old}</i> : old}
        {cut < part.length && <mark>{part.slice(cut)}</mark>}
      </span>
    );
  });
}
