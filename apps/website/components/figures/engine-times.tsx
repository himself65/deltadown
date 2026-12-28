import { count, digits } from '@/lib/format';
import { pick } from '@/lib/i18n';
import { must } from '@/lib/must';
import { engines } from '@/lib/results';
import { Seen } from './seen';

const names = [
  ['Chrome', 'V8'],
  ['Safari', 'JavaScriptCore'],
  ['Firefox', 'SpiderMonkey'],
  ['React Native', 'Hermes'],
] as const;

/** One update in each engine, next to reading the whole answer again. */
export function EngineTimes({ locale }: { locale: string }) {
  const t = (en: string, zh: string) => pick(locale, { en, zh });
  const { about, results } = engines;
  return (
    <figure className="not-prose">
      <Seen className="engine-times">
        {names.map(([where, engine]) => {
          const { write, again } = must(results.find((result) => result.engine === engine));
          // Rounded down with 5% to spare, because two runs differ by up to that much.
          const times = Math.floor((0.95 * again.p95) / write.p95 / 10) * 10;
          return (
            <li key={engine}>
              <h3>{where} <small>{engine}</small></h3>
              <p className="engine-factor">{locale === 'zh' && <small>快 </small>}{times}{t('× ', ' ')}<small>{t('faster', '倍')}</small></p>
              <dl>
                <div>
                  <dt>{t('Rereading everything', '每次重读全文')}</dt>
                  <dd>{digits(again.p95)} ms</dd>
                  <i aria-hidden />
                </div>
                <div data-ours>
                  <dt>deltadown</dt>
                  <dd>{digits(write.p95)} ms</dd>
                  <i aria-hidden style={{ width: `${((write.p95 / again.p95) * 100).toFixed(2)}%` }} />
                </div>
              </dl>
            </li>
          );
        })}
      </Seen>
      <figcaption className="home-note">
        {t(
          `Time to parse one update of ${String(about.step)} characters in an answer of ${count(about.characters)}, 95th percentile, without drawing it. The whole answer is read with Marked. ${about.machine}; a phone needs longer for both.`,
          `回答共 ${count(about.characters)} 字符，每次新增 ${String(about.step)} 个。图中是解析一次更新的耗时（P95），不含渲染；重读全文用的是 Marked。测试机器：${about.machine}，手机上两者都会更慢。`,
        )}
      </figcaption>
    </figure>
  );
}
