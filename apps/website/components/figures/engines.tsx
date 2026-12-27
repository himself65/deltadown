import { count, digits } from '@/lib/format';
import { pick } from '@/lib/i18n';
import { engines } from '@/lib/results';

// The scale is logarithmic, from 0.001 to 20 milliseconds.
const x = (ms: number) => ((Math.log10(ms) + 3) / (Math.log10(20) + 3)) * 100;
const ticks = [0.001, 0.01, 0.1, 1, 10];

const uses = (engine: string, locale: string) =>
  pick<Record<string, string>>(locale, {
    en: {
      V8: 'Chrome, Node.js, Android WebView',
      SpiderMonkey: 'Firefox',
      JavaScriptCore: 'Safari, WKWebView',
      'JavaScriptCore, no JIT': 'inside an iOS app',
      Hermes: 'React Native',
    },
    zh: {
      V8: 'Chrome、Node.js、Android WebView',
      SpiderMonkey: 'Firefox',
      JavaScriptCore: 'Safari、WKWebView',
      'JavaScriptCore, no JIT': 'iOS App 里直接调用',
      Hermes: 'React Native',
    },
  })[engine];

/** The 95th percentile of one write in each engine, next to Marked reading all text again. */
export function Engines({ locale }: { locale: string }) {
  const t = (en: string, zh: string) => pick(locale, { en, zh });
  const { about, results } = engines;
  return (
    <figure className="engines not-prose">
      <table className="w-full border-collapse text-sm tabular-nums">
        <thead>
          <tr className="text-fd-muted-foreground">
            <th scope="col" className="pb-3 text-start font-normal">{t('Engine', '引擎')}</th>
            <th scope="col" className="pb-3 text-end font-normal whitespace-nowrap">
              <span className="inline-flex items-center gap-2"><i aria-hidden className="size-2.5 bg-pen" />{t('one write', '写入一次')}</span>
            </th>
            <th aria-hidden className="relative hidden w-1/2 sm:table-cell">
              {ticks.map((ms) => (
                <span key={ms} className="absolute bottom-3 -translate-x-1/2 text-xs font-normal" style={{ left: `calc(2rem + (100% - 4rem) * ${String(x(ms) / 100)})` }}>
                  {ms}
                </span>
              ))}
            </th>
            <th scope="col" className="ps-4 pb-3 text-end font-normal whitespace-nowrap">
              <span className="inline-flex items-center gap-2"><i aria-hidden className="size-2.5 border border-fd-foreground" />{t('all text again', '从头解析')}</span>
            </th>
          </tr>
        </thead>
        <tbody>
          {results.map(({ engine, write, again }) => (
            <tr key={engine} className="border-t">
              <th scope="row" className="py-3.5 pe-4 text-start font-medium">
                {engine}
                <span className="block text-xs font-normal text-fd-muted-foreground">{uses(engine, locale)}</span>
              </th>
              <td className="text-end whitespace-nowrap">{digits(write.p95)} ms</td>
              <td aria-hidden className="hidden px-8 sm:table-cell">
                <div className="relative h-6">
                  {ticks.map((ms) => (
                    <i key={ms} className="absolute -inset-y-3.5 w-px bg-fd-border" style={{ left: `${String(x(ms))}%` }} />
                  ))}
                  <i className="absolute top-1/2 h-px bg-thread" style={{ left: `${String(x(write.p95))}%`, width: `${String(x(again.p95) - x(write.p95))}%` }} />
                  <i className="absolute top-1/2 size-2.5 -translate-1/2 bg-pen" style={{ left: `${String(x(write.p95))}%` }} />
                  <i className="absolute top-1/2 size-2.5 -translate-1/2 border border-fd-foreground bg-fd-background" style={{ left: `${String(x(again.p95))}%` }} />
                </div>
              </td>
              <td className="text-end whitespace-nowrap">{digits(again.p95)} ms</td>
            </tr>
          ))}
        </tbody>
      </table>
      <figcaption className="mt-5 max-w-[75ch] text-sm leading-relaxed text-fd-muted-foreground">
        {t(
          `95th percentile over an answer of ${count(about.characters)} characters, ${String(about.step)} per write, on ${about.machine}. Each step of the scale is ten times the one before it.`,
          `一个 ${count(about.characters)} 字符的回答，每次写入 ${String(about.step)} 个，取第 95 百分位，机器是 ${about.machine}。横轴每一格是前一格的十倍。`,
        )}
      </figcaption>
    </figure>
  );
}
