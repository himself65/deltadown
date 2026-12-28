'use client';
import { useEffect, useRef, useState } from 'react';
import { must } from '@/lib/must';
import { still } from '@/lib/still';

interface Row { name: string; note: string; mb: number }

/** The dots in a row, on a phone and on a wide screen. */
const widths = [100, 180];
const seconds = 2;

const size = (mb: number) => (Math.round(mb) < 1000 ? `${String(Math.round(mb))} MB` : `${(mb / 1000).toFixed(1)} GB`);

/** Full rows of dots, and the start of one more. */
const shape = (dots: number, columns: number) => {
  const rows = Math.floor(dots / columns);
  return `M0 0H${String(columns)}V${String(rows)}H${String(dots % columns)}V${String(rows + 1)}H0Z`;
};

/** All rows count up from zero at the same pace, so the one with the most memory takes the longest. A dot stands for `dot` megabytes. */
export function Dots({ rows, dot }: { rows: Row[]; dot: number }) {
  const most = Math.max(...rows.map(({ mb }) => mb));
  const [shown, setShown] = useState(most);
  const ref = useRef<HTMLUListElement>(null);

  useEffect(() => {
    if (still()) return;
    const list = must(ref.current);
    let next = 0;
    let start: number | undefined;
    const draw = (now: number) => {
      start ??= now;
      const part = Math.min(1, (now - start) / 1000 / seconds);
      // Slow at first, because the short rows end within the first few dots.
      setShown(most * part ** 3);
      if (part < 1) next = requestAnimationFrame(draw);
    };
    const view = new IntersectionObserver(([entry]) => {
      if (!entry?.isIntersecting) {
        // The rows wait at zero, so that no number has to disappear when they start.
        setShown(0);
        return;
      }
      view.disconnect();
      next = requestAnimationFrame(draw);
    }, { rootMargin: '0px 0px -30% 0px' });
    view.observe(list);
    return () => { view.disconnect(); cancelAnimationFrame(next); };
  }, [most]);

  return (
    <ul ref={ref} className="dots">
      {rows.map(({ name, note, mb }, i) => {
        const dots = Math.max(1, Math.round(mb / dot));
        const now = Math.min(mb, shown);
        return (
          <li key={name} data-ours={i === 0 || undefined}>
            <div>
              <h3>{name}</h3>
              <p>{note}</p>
            </div>
            <b>{size(now)}</b>
            {widths.map((columns) => (
              <svg key={columns} aria-hidden viewBox={`0 0 ${String(columns)} ${String(Math.ceil(dots / columns))}`}>
                <pattern id={`dots-${String(columns)}-${String(i)}`} width="1" height="1" patternUnits="userSpaceOnUse">
                  <rect x="0.12" y="0.12" width="0.76" height="0.76" rx="0.16" />
                </pattern>
                <path d={shape(now < mb ? Math.min(dots, Math.floor(now / dot)) : dots, columns)} fill={`url(#dots-${String(columns)}-${String(i)})`} />
              </svg>
            ))}
          </li>
        );
      })}
    </ul>
  );
}
