import { defineI18n } from 'fumadocs-core/i18n';

// A static site cannot rewrite paths, so every address names its language.
export const i18n = defineI18n({ defaultLanguage: 'en', languages: ['en', 'zh'] });

export type Locale = (typeof i18n.languages)[number];

/** Picks the text for a language. English is the fallback. */
export function pick<T>(locale: string, text: { en: T; zh: T }): T {
  return locale === 'zh' ? text.zh : text.en;
}
