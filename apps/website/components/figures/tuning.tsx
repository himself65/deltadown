import { pick } from '@/lib/i18n';

/** What the library does for the engine: `appendPrefix` and `detach` in snapshot.ts, `update` in index.ts. */
const items = [
  {
    title: { en: 'Finished parts are kept', zh: '写完的部分不重做' },
    text: {
      en: 'A paragraph that is complete stays as it is. Only the last one changes.',
      zh: '已经写完的段落直接沿用，只更新正在写的那一段。',
    },
  },
  {
    title: { en: 'Old text is let go', zh: '用完的文字及时释放' },
    text: {
      en: 'A short piece of text can keep a whole old answer in memory. deltadown makes sure that it does not.',
      zh: '有时只留下一小段文字，整篇旧回答也会跟着占内存。deltadown 避免了这种情况。',
    },
  },
  {
    title: { en: 'Your text is not copied', zh: '不多存一份全文' },
    text: {
      en: 'If your app already holds the full answer, deltadown uses it and does not build a second one.',
      zh: '如果你的应用已经有完整回答，deltadown 直接用它，不会再拼一份。',
    },
  },
];

export function Tuning({ locale }: { locale: string }) {
  return (
    <ul className="tuning">
      {items.map(({ title, text }) => (
        <li key={title.en}>
          <h3>{pick(locale, title)}</h3>
          <p>{pick(locale, text)}</p>
        </li>
      ))}
    </ul>
  );
}
