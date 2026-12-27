'use client';
import { type ReactNode, useState } from 'react';
import { cn } from '@/lib/cn';
import { count } from '@/lib/format';
import { pick } from '@/lib/i18n';
import type { Write } from '@/lib/record';

/** Lets the reader pick a write, and says what that write read. */
export function Probe({
  text,
  writes,
  again,
  read,
  locale,
  className,
  slot,
  children,
}: {
  text: string;
  writes: Write[];
  again: number;
  read: number;
  locale: string;
  className?: string;
  slot?: ReactNode;
  children: ReactNode;
}) {
  const [at, setAt] = useState<number>();
  const write = at === undefined ? undefined : writes[at];
  const own = write?.read.reduce((sum, [from, to]) => sum + to - from, 0) ?? read;
  return (
    <figure className="not-prose">
      <div className={cn('relative', className)}>
        {children}
        {write && at !== undefined && (
          <span
            aria-hidden
            className="pointer-events-none absolute top-0 w-px bg-fd-foreground/70"
            style={{ left: `${String(((at + 0.5) / writes.length) * 100)}%`, height: `${String((write.end / text.length) * 100)}%` }}
          />
        )}
        <input
          type="range"
          min={0}
          max={writes.length - 1}
          value={at ?? writes.length - 1}
          aria-label={pick(locale, { en: 'Pick a write', zh: '选一次写入' })}
          className="curtain-probe absolute inset-0 size-full cursor-crosshair opacity-0"
          onChange={(event) => { setAt(Number(event.target.value)); }}
          onPointerMove={(event) => {
            const box = event.currentTarget.getBoundingClientRect();
            const next = Math.floor(((event.clientX - box.left) / box.width) * writes.length);
            setAt(Math.max(0, Math.min(writes.length - 1, next)));
          }}
          onPointerLeave={() => { setAt(undefined); }}
          onBlur={() => { setAt(undefined); }}
        />
        {slot}
      </div>
      <figcaption className="mt-5 grid gap-x-8 gap-y-2 border-t pt-4 text-sm text-fd-muted-foreground tabular-nums sm:grid-cols-[auto_auto_1fr]">
        <span className="flex items-center gap-2.5">
          <i aria-hidden className="h-4 w-px bg-thread" />
          {pick(locale, { en: 'read by Marked, starting over', zh: '每次从头解析，Marked 要读' })}
          <b className="font-medium text-fd-foreground">{count(write?.end ?? again)}</b>
        </span>
        <span className="flex items-center gap-2.5">
          <i aria-hidden className="h-4 w-1.5 bg-pen" />
          {pick(locale, { en: 'new text, and what Marked reads again', zh: '新到的字，加上 Marked 重读的' })}
          <b className="font-medium text-fd-foreground">{count(own)}</b>
        </span>
        <span className="truncate font-mono text-xs leading-5 sm:text-end">
          {write ? (
            <mark className="bg-mark px-1 text-mark-ink">
              {write.read.map(([from, to]) => text.slice(from, to)).join(' … ').replace(/\n/g, '↵')}
            </mark>
          ) : (
            pick(locale, {
              en: `one answer, ${count(text.length)} characters, ${String(writes.length)} writes`,
              zh: `同一个回答，${count(text.length)} 个字符，分 ${String(writes.length)} 次写入`,
            })
          )}
        </span>
      </figcaption>
    </figure>
  );
}
