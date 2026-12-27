import { pick } from '@/lib/i18n';
import { characters, type Library, libraryNames, react, result, type TextName, textLabel } from '@/lib/results';
import { GrowthPanels } from './growth-panels';

const texts: TextName[] = ['answer', 'code', 'list', 'table'];
const libraries: Library[] = ['streamdown', 'react-markdown', 'markdown-to-jsx', 'deltadown-styled'];

/** Time per update while a text gets longer, for each library. All panels share one scale. */
export function Growth({ locale }: { locale: string }) {
  const { about } = react;
  return (
    <GrowthPanels
      locale={locale}
      libraries={libraries.map((id) => ({ id, name: libraryNames[id] }))}
      panels={texts.map((text) => ({
        id: text,
        label: textLabel(text, locale),
        characters: characters(text),
        lines: libraries.map((library) => result(text, library).line),
      }))}
      note={pick(locale, {
        en: `Time for one update of ${String(about.step)} characters, from the text to the DOM. Style, layout and paint not included.`,
        zh: `每次更新 ${String(about.step)} 个字符，从拿到文字到写进 DOM 的时间，不含样式、布局和绘制。`,
      })}
    />
  );
}
