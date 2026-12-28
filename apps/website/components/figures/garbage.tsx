import { count } from '@/lib/format';
import { pick } from '@/lib/i18n';
import { parserMemory } from '@/lib/results';
import { Dots } from './dots';

const names = ['deltadown', 'marked', 'markdown-it', 'remark'] as const;
/** Megabytes for each dot. */
const dot = 8;

const notes = {
  deltadown: { en: 'reads only the new text', zh: '只读新增的内容' },
  marked: { en: 'rereads the whole answer', zh: '每次重读全文' },
  'markdown-it': { en: 'rereads the whole answer', zh: '每次重读全文' },
  remark: { en: 'used by react-markdown', zh: 'react-markdown 用的就是它' },
};

const size = (mb: number) => (mb < 1000 ? `${String(Math.round(mb))} MB` : `${(mb / 1000).toFixed(1)} GB`);

/** The memory that parsers allocate for the same answer. */
export function Garbage({ locale, more }: { locale: string; more: React.ReactNode }) {
  const { about, results } = parserMemory;
  return (
    <figure className="not-prose">
      <Dots
        rows={names.map((name) => {
          const mb = results[name].created / 1e6;
          return { name, note: pick(locale, notes[name]), dots: Math.max(1, Math.round(mb / dot)), value: size(mb) };
        })}
      />
      <figcaption className="home-note">
        {pick(locale, {
          en: `Each dot is ${String(dot)} MB. Memory allocated in total to parse an answer of ${count(about.characters)} characters that arrives ${String(about.step)} at a time. `,
          zh: `一个点代表 ${String(dot)} MB。回答共 ${count(about.characters)} 字符，每次到达 ${String(about.step)} 个，图中是解析全程累计分配的内存。`,
        })}
        {more}
      </figcaption>
    </figure>
  );
}
