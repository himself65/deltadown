import type { Write } from '@/lib/record';
import { units } from '@/lib/record';
import { pick } from '@/lib/i18n';
import { cn } from '@/lib/cn';
import { Probe } from './probe';

/**
 * One column per write, the document from top to bottom. A gray line is what a parser reads that
 * starts over. The yellow end is what this library reads: the new text, and whatever Marked is
 * given again.
 */
export function Curtain({
  text,
  writes,
  locale,
  play,
  className,
  children,
}: {
  text: string;
  writes: Write[];
  locale: string;
  play?: boolean;
  className?: string;
  children?: React.ReactNode;
}) {
  const again = writes.reduce((sum, w) => sum + w.end, 0);
  const read = writes.reduce((sum, w) => sum + units(w), 0);
  const label = pick(locale, {
    en: `${String(writes.length)} writes. Starting over each time, Marked reads ${again.toLocaleString('en')} characters. With this library it is ${read.toLocaleString('en')}, new text included.`,
    zh: `共 ${String(writes.length)} 次写入。每次从头解析，Marked 一共要读 ${again.toLocaleString('en')} 个字符。用这个库，连新到的字一起是 ${read.toLocaleString('en')} 个。`,
  });
  return (
    <Probe text={text} writes={writes} again={again} read={read} locale={locale} className={className} slot={children}>
      <svg
        viewBox={`0 0 ${String(writes.length)} ${String(text.length)}`}
        preserveAspectRatio="none"
        role="img"
        aria-label={label}
        className={cn('curtain absolute inset-0 size-full', play && 'curtain-play')}
      >
        {writes.map(({ end, read }, i) => (
          <g key={end} style={{ '--i': i } as React.CSSProperties}>
            <line x1={i + 0.5} x2={i + 0.5} y1={0} y2={end} className="curtain-thread" />
            {read.map(([from, to]) => (
              <rect key={from} x={i + 0.18} width={0.64} y={from} height={to - from} className="curtain-tip" />
            ))}
          </g>
        ))}
      </svg>
    </Probe>
  );
}
