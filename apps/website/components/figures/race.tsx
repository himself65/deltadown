import { pick } from '@/lib/i18n';
import { racers } from '@/lib/race';
import { characters, download, libraryNames, react, result, type TextName, textLabel } from '@/lib/results';
import { RaceTrack } from './race-track';

const texts: TextName[] = ['answer', 'paragraph', 'code', 'list', 'table'];

/** All updates of one answer, added up: how long each library works on them. */
export function Race({ locale }: { locale: string }) {
  const { about } = react;
  const sizes = racers.map((library) => download(about.sizes[library]));
  return (
    <RaceTrack
      locale={locale}
      names={racers.map((library) => libraryNames[library])}
      races={texts.map((id) => ({
        id,
        label: textLabel(id, locale),
        characters: characters(id),
        totals: racers.map((library) => result(id, library).total),
      }))}
      step={about.step}
      size={Math.round(sizes.reduce((sum, size) => sum + size, 0) / 10_000) * 10}
      machine={pick(locale, {
        en: `Chromium ${String(about.chromium.split('.')[0])}, production React ${about.versions.react}, ${about.machine}.`,
        zh: `Chromium ${String(about.chromium.split('.')[0])}，React ${about.versions.react} 生产版，${about.machine}。`,
      })}
    />
  );
}
