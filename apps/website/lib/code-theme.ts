import type { Theme } from '@pierre/highlights';

/** Two quiet hues: violet for the language, green for text in quotes. Everything else is the page's ink. */
function theme(
  name: string,
  appearance: 'light' | 'dark',
  c: { ink: string; soft: string; faint: string; word: string; text: string; back: string },
): Theme {
  const of = (color: string, names: string[]) => names.map((key) => [key, { color }] as const);
  return {
    name,
    appearance,
    style: {
      'editor.background': c.back,
      'editor.foreground': c.ink,
      syntax: Object.fromEntries<{ color: string; font_style?: 'italic'; font_weight?: number }>([
        ...of(c.faint, ['comment', 'comment.doc', 'comment.documentation', 'predictive', 'hint']),
        ...of(c.word, ['keyword', 'keyword.operator', 'preproc', 'tag', 'label', 'title']),
        ...of(c.text, [
          'string', 'string.escape', 'string.regex', 'string.regexp', 'string.special',
          'string.special.symbol', 'text.literal', 'link_text', 'link_uri', 'diff.plus',
        ]),
        ...of(c.soft, [
          'operator', 'punctuation', 'punctuation.bracket', 'punctuation.delimiter',
          'punctuation.special', 'punctuation.list_marker', 'type', 'type.builtin', 'attribute',
        ]),
        ...of(c.ink, [
          'boolean', 'constant', 'constant.builtin', 'constructor', 'embedded', 'enum', 'function',
          'function.builtin', 'function.method', 'function.method.call', 'namespace', 'number',
          'primary', 'property', 'selector', 'variable', 'variable.member', 'variant',
        ]),
        ['emphasis', { color: c.ink, font_style: 'italic' }],
        ['emphasis.strong', { color: c.ink, font_weight: 600 }],
        ['diff.minus', { color: c.faint }],
      ]),
    },
  };
}

export const light = theme('docs-light', 'light', {
  ink: '#1b1c20', soft: '#5b5d66', faint: '#6b6d76', word: '#544bd1', text: '#0a7048', back: '#f7f7f9',
});

export const dark = theme('docs-dark', 'dark', {
  ink: '#e6e6ea', soft: '#a2a4ae', faint: '#7d808b', word: '#a5a2ff', text: '#7fd3ab', back: '#141518',
});

/** The first page: the yellow of the logo for text in quotes, on a ground that is dark in both themes. */
export const home = theme('home', 'dark', {
  ink: '#ededf0', soft: '#c3c5cd', faint: '#8a8d98', word: '#9cc4ff', text: '#ffcb59', back: '#17181b',
});
