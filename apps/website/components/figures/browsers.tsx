import { digits } from '@/lib/format';
import { pick } from '@/lib/i18n';
import { must } from '@/lib/must';
import { engines } from '@/lib/results';

const browsers = [
  ['Chrome', 'V8'],
  ['Safari', 'JavaScriptCore'],
  ['Firefox', 'SpiderMonkey'],
] as const;

/** One write in the engine of each browser, next to Marked reading all text again. */
export function Browsers({ locale }: { locale: string }) {
  const t = (en: string, zh: string) => pick(locale, { en, zh });
  const { about, results } = engines;
  const rows = browsers.map(([browser, name]) => ({ browser, ...must(results.find(({ engine }) => engine === name)) }));
  const longest = Math.max(...rows.map(({ again }) => again.p95));
  return (
    <figure className="not-prose">
      <dl className="browsers">
        {rows.map(({ browser, engine, write, again }) => (
          <div key={browser}>
            <dt>
              {browser} <small>{engine}</small>
            </dt>
            {[
              ['deltadown', write.p95] as const,
              [t('Marked, all text again', 'Marked 从头解析'), again.p95] as const,
            ].map(([name, ms], i) => (
              <dd key={name} data-ours={i === 0 || undefined}>
                <span>{name}</span>
                <i aria-hidden style={{ '--part': ms / longest } as React.CSSProperties} />
                <b>{digits(ms)} ms</b>
              </dd>
            ))}
          </div>
        ))}
      </dl>
      <figcaption className="mt-6 max-w-[75ch] text-sm leading-relaxed text-fd-muted-foreground">
        {t(
          `Parsing only, 95th percentile over an answer of ${about.characters.toLocaleString('en')} characters, ${String(about.step)} per write, in the JavaScript engine of each browser on ${about.machine}.`,
          `只算解析。一个 ${about.characters.toLocaleString('en')} 字符的回答，每次写入 ${String(about.step)} 个，取第 95 百分位，在各浏览器的 JavaScript 引擎里测，机器是 ${about.machine}。`,
        )}
      </figcaption>
    </figure>
  );
}
