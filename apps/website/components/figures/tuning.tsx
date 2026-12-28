import { pick } from '@/lib/i18n';

const cells = 12;

/** What the library does for the engine. Each strip is the text, or the blocks, of one answer. */
const items = [
  {
    id: 'copy',
    // `detach` in snapshot.ts
    title: { en: 'Small pieces do not hold the whole answer', zh: '旧文本及时释放' },
    text: {
      en: 'In V8, a short slice can keep the full text in memory. deltadown copies the new piece out, so the old text can be freed.',
      zh: '在 V8 里，哪怕只截取一小段文字，也可能让整段原文一直占着内存。deltadown 会单独复制新增的部分，让原文可以被回收。',
    },
  },
  {
    id: 'join',
    // `update` in index.ts
    title: { en: 'Long text is not joined twice', zh: '长文本不重复拼接' },
    text: {
      en: 'Engines put off joining strings until the text is read, and then copy all of it. When you pass the full answer, deltadown keeps your string and does not build its own.',
      zh: '引擎拼接字符串时不会马上合并，等到读取时才整段复制。传入完整回答时，deltadown 直接使用你的字符串，不再另外拼一份。',
    },
  },
  {
    id: 'keep',
    // `appendPrefix` in snapshot.ts
    title: { en: 'Finished blocks stay the same objects', zh: '已完成的内容不重建' },
    text: {
      en: 'An update replaces the last block and reuses the ones before it. There are fewer new objects, so there is less to clean up.',
      zh: '每次更新只替换最后一块，前面的对象直接复用。临时对象更少，垃圾回收的负担也更轻。',
    },
  },
];

export function Tuning({ locale }: { locale: string }) {
  return (
    <ul className="tuning">
      {items.map(({ id, title, text }) => (
        <li key={id}>
          <div aria-hidden data-kind={id}>
            {Array.from({ length: cells }, (_, i) => <i key={i} />)}
          </div>
          <h3>{pick(locale, title)}</h3>
          <p>{pick(locale, text)}</p>
        </li>
      ))}
    </ul>
  );
}
