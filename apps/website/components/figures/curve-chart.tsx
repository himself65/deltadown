'use client';
import { Markdown } from '@deltadown/react';
import type { MarkdownOptions } from 'deltadown';
import { type ReactNode, useEffect, useRef, useState } from 'react';
import { count as digits } from '@/lib/format';
import { must } from '@/lib/must';
import { still } from '@/lib/still';

interface Line { name: string; times: number[]; memory: number[] }
interface Text { chart: string; same: string; question: string; screen: string; frame: string; time: string; memory: string; skip: string; play: string; pause: string; again: string }

const options: MarkdownOptions = { cjkEmphasis: true };
const seconds = 30;
/** The first time, the lines arrive at once: nobody has to wait for the result. */
const firstSeconds = 2;
const frame = 1000 / 120;
/** Each point is the median of three updates. */
const group = 3;

const median = (values: number[]) => must(values.toSorted((a, b) => a - b)[values.length >> 1]);

/** Every update adds its measured time to the lines. Below them, the answer is written. */
export function CurveChart({ answer, step, lines, text, note }: { answer: string; step: number; lines: Line[]; text: Text; note: ReactNode }) {
  const updates = must(lines[0]).times.length;
  const [at, setAt] = useState(updates);
  const [playing, setPlaying] = useState(false);
  const [first, setFirst] = useState(true);
  const [ready, setReady] = useState(false);
  const plotRef = useRef<HTMLDivElement>(null);
  const paperRef = useRef<HTMLDivElement>(null);
  const count = Math.floor(at);
  const over = count >= updates;
  const running = playing && !over;
  const shown = first ? updates : count;

  useEffect(() => {
    const plot = must(plotRef.current);
    const view = new IntersectionObserver(([entry]) => {
      // Who comes back to the chart sees the result, and does not wait again.
      if (entry && !entry.isIntersecting) setAt(updates);
    });
    view.observe(must(plot.parentElement));
    const start = requestAnimationFrame(() => {
      setReady(true);
      if (still()) return;
      setAt(0);
      setPlaying(true);
    });
    return () => { view.disconnect(); cancelAnimationFrame(start); };
  }, [updates]);

  useEffect(() => {
    if (!running) return;
    let next = 0;
    let before: number | undefined;
    const draw = (now: number) => {
      const passed = Math.min(100, now - (before ?? now)) / 1000;
      before = now;
      // The page glides to the newest text instead of jumping a line at a time.
      const paper = paperRef.current;
      const rest = paper ? paper.scrollHeight - paper.clientHeight - paper.scrollTop : 0;
      if (rest > 0) paper?.scrollBy(0, Math.max(1, rest * 0.08));
      setAt((from) => Math.min(updates, from + (updates / (first ? firstSeconds : seconds)) * passed));
      next = requestAnimationFrame(draw);
    };
    next = requestAnimationFrame(draw);
    return () => { cancelAnimationFrame(next); };
  }, [running, updates, first]);

  // The end of the answer, also after a skip.
  useEffect(() => {
    if (playing && over) paperRef.current?.scrollTo({ top: paperRef.current.scrollHeight, behavior: 'instant' });
  }, [playing, over]);

  const top = Math.max(...lines.flatMap(({ times }) => times)) * 1.08;
  const y = (ms: number) => (1000 - (ms / top) * 1000).toFixed(1);
  const path = (times: number[]) =>
    Array.from({ length: Math.ceil(count / group) }, (_, i) => {
      const x = (Math.min(count, (i + 1) * group) / updates) * 1000;
      return `${i ? 'L' : 'M0 1000L'}${x.toFixed(1)} ${y(median(times.slice(i * group, Math.min(count, (i + 1) * group))))}`;
    }).join('');

  return (
    <>
      <div className="curve-band">
        <div ref={plotRef} className="curve" data-ready={ready || undefined}>
          <svg viewBox="0 0 1000 1000" preserveAspectRatio="none" role="img"
            aria-label={`${text.chart}. ${lines.map(({ name, times }) => `${name}: ${total(times)} ms`).join(', ')}`}>
            {[...lines.entries()].reverse().map(([i, { name, times }]) => <path key={name} d={path(times)} className="curve-line" data-line={i} />)}
          </svg>
          <div aria-hidden>
            <p className="curve-guide" style={{ bottom: `${String((frame / top) * 100)}%` }}><span>{text.screen}<br />{text.frame}</span></p>
            {running && <i className="curve-head" style={{ left: `${String((at / updates) * 100)}%` }} />}
          </div>
        </div>
        <table className="curve-legend">
          <thead><tr><td /><th scope="col">{text.time}</th><th scope="col">{text.memory}</th></tr></thead>
          <tbody>
            {[...lines.entries()].reverse().map(([i, { name, times, memory }]) => (
              <tr key={name} data-line={i}>
                <th scope="row"><svg viewBox="0 0 20 8" aria-hidden><path d="M0 4h20" className="curve-line" data-line={i} /></svg>{name}</th>
                <td>{total(times.slice(0, shown))} ms</td>
                <td>{digits(Math.round(along(memory, shown / updates) / 1e6))} MB</td>
              </tr>
            ))}
          </tbody>
        </table>
        <div className="curve-foot">
          <button type="button" aria-label={running ? text.pause : over ? text.again : text.play} onClick={() => {
            if (over) {
              setFirst(false);
              setAt(0);
              paperRef.current?.scrollTo(0, 0);
            }
            setPlaying(!running);
          }}>
            <svg viewBox="0 0 16 16" aria-hidden>
              <path d={running ? 'M5.5 3.5v9M10.5 3.5v9' : over ? 'M12.8 9.5A5 5 0 1 1 12.3 5M12.6 2v3.2H9.4' : 'M5 3.2v9.6L12.5 8z'} />
            </svg>
          </button>
          {!over && !first && <button type="button" onClick={() => { setAt(updates); }}>{text.skip}</button>}
          {note}
        </div>
      </div>
      <div className="paper" data-ready={ready || undefined}>
        <div>
          <p>{text.same}</p>
          <p>{text.question}</p>
        </div>
        <div ref={paperRef} className="answer" data-running={running || undefined}>
          <Markdown options={options} parseIncompleteMarkdown={!over}>{answer.slice(0, Math.floor(at * step))}</Markdown>
        </div>
      </div>
    </>
  );
}

const total = (times: number[]) => digits(Math.round(times.reduce((all, ms) => all + ms, 0)));

/** The value at a part of the way, from values at equal distances. The first one is not at the start. */
function along(values: number[], part: number) {
  const at = part * values.length;
  const i = Math.floor(at);
  const before = values[i - 1] ?? 0;
  return before + ((values[i] ?? before) - before) * (at - i);
}
