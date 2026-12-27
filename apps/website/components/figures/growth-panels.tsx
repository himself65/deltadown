'use client';
import { must } from '@/lib/must';
import { useState } from 'react';
import { cn } from '@/lib/cn';
import { count, digits } from '@/lib/format';
import { pick } from '@/lib/i18n';

interface Panel {
  id: string;
  label: string;
  characters: number;
  /** One line per library, in milliseconds. */
  lines: number[][];
}

const top = 13;
const frame = 1000 / 120;
const y = (ms: number) => 100 - (ms / top) * 100;

export function GrowthPanels({
  locale,
  libraries,
  panels,
  note,
}: {
  locale: string;
  libraries: { id: string; name: string }[];
  panels: Panel[];
  note: string;
}) {
  const [at, setAt] = useState<{ panel: number; x: number }>();
  const panel = at && panels[at.panel];
  const t = (en: string, zh: string) => pick(locale, { en, zh });
  const value = (line: number[], x: number) => must(line[Math.min(line.length - 1, Math.floor(x * line.length))]);
  return (
    <figure className="growth not-prose">
      <ul className="flex flex-wrap gap-x-7 gap-y-1.5 text-sm">
        {[...libraries.entries()].reverse().map(([i, { id, name }]) => (
          <li key={id} className="flex items-center gap-2.5">
            <svg viewBox="0 0 20 4" aria-hidden className="h-1 w-5">
              <line x1="0" x2="20" y1="2" y2="2" className={`growth-${id}`} />
            </svg>
            <span className={cn(id === 'deltadown-styled' ? 'font-medium' : 'text-fd-muted-foreground')}>{name}</span>
            <span className="min-w-14 tabular-nums">{panel && `${digits(value(must(panel.lines[i]), at.x))} ms`}</span>
          </li>
        ))}
      </ul>
      <div className="mt-6 grid gap-x-6 gap-y-10 sm:grid-cols-2 lg:grid-cols-4">
        {panels.map(({ id, label, characters, lines }, p) => (
          <div key={id}>
            <div
              className="relative h-56 cursor-crosshair touch-pan-y border-b border-fd-foreground"
              onPointerMove={(event) => {
                const box = event.currentTarget.getBoundingClientRect();
                setAt({ panel: p, x: Math.max(0, Math.min(1, (event.clientX - box.left) / box.width)) });
              }}
              onPointerLeave={() => { setAt(undefined); }}
            >
              <svg
                viewBox="0 0 100 100"
                preserveAspectRatio="none"
                role="img"
                aria-label={libraries.map(({ name }, i) => `${name}: ${t('at most', '最多')} ${digits(Math.max(...must(lines[i])))} ms`).join('. ')}
                className="absolute inset-0 size-full overflow-visible"
              >
                {[5, 10].map((ms) => (
                  <line key={ms} x1="0" x2="100" y1={y(ms)} y2={y(ms)} className="growth-grid" />
                ))}
                <line x1="0" x2="100" y1={y(frame)} y2={y(frame)} className="growth-frame" />
                {lines.map((line, i) => (
                  <polyline
                    key={must(libraries[i]).id}
                    points={line.map((ms, x) => `${(((x + 0.5) / line.length) * 100).toFixed(1)},${y(ms).toFixed(2)}`).join(' ')}
                    className={`growth-line growth-${must(libraries[i]).id}`}
                  />
                ))}
              </svg>
              {[5, 10].map((ms) => (
                <span key={ms} aria-hidden className="growth-tick" style={{ top: `${String(y(ms))}%` }}>{ms} ms</span>
              ))}
              <span aria-hidden className="growth-tick" style={{ top: `${String(y(frame))}%` }}>
                {t('a frame at 120 Hz', '120 Hz 的一帧')}
              </span>
              {p === panels.length - 1 &&
                libraries.map(({ id, name }, i) =>
                  id === 'deltadown-styled' ? null : (
                    <span key={id} aria-hidden className="growth-name" style={{ top: `${String(y(must(must(lines[i]).at(-1))))}%` }}>{name}</span>
                  ),
                )}
              {at?.panel === p && (
                <span aria-hidden className="pointer-events-none absolute inset-y-0 w-px bg-fd-foreground/60" style={{ left: `${String(at.x * 100)}%` }} />
              )}
            </div>
            <p className="mt-2.5 flex justify-between gap-4 text-sm">
              <span className="font-medium">{label}</span>
              <span className="text-fd-muted-foreground tabular-nums">
                {t(`${count(at?.panel === p ? Math.round(at.x * characters) : characters)} characters`,
                  `${count(at?.panel === p ? Math.round(at.x * characters) : characters)} 字符`)}
              </span>
            </p>
          </div>
        ))}
      </div>
      <figcaption className="mt-6 max-w-[75ch] text-sm leading-relaxed text-fd-muted-foreground">{note}</figcaption>
    </figure>
  );
}
