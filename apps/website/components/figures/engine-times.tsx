import { count } from '@/lib/format';
import { pick } from '@/lib/i18n';
import { must } from '@/lib/must';
import { engines } from '@/lib/results';

const names = [
  ['V8', 'Chrome, Node.js'],
  ['JavaScriptCore', 'Safari'],
  ['SpiderMonkey', 'Firefox'],
  ['Hermes', 'React Native'],
] as const;

/** The time to read one update in each engine. */
export function EngineTimes({ locale }: { locale: string }) {
  const { about, results } = engines;
  return (
    <figure className="not-prose">
      <dl className="engine-times">
        {names.map(([name, where]) => (
          <div key={name}>
            <dt>{name} <small>{pick(locale, { en: where, zh: where.replace(', ', '、') })}</small></dt>
            <dd>{(must(results.find(({ engine }) => engine === name)).write.p95 * 1000).toPrecision(2)} µs</dd>
          </div>
        ))}
      </dl>
      <figcaption className="mt-7 max-w-[75ch] text-sm leading-relaxed text-fd-muted-foreground">
        {pick(locale, {
          en: `Time to parse one update of ${String(about.step)} characters, 95th percentile, in an answer of ${count(about.characters)} characters. ${about.machine}.`,
          zh: `在一篇 ${count(about.characters)} 字符的回答里，每次新增 ${String(about.step)} 个字符的解析耗时（P95）。测试机器：${about.machine}。`,
        })}
      </figcaption>
    </figure>
  );
}
