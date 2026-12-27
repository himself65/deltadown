import { type ComponentType, type CSSProperties, useEffect, useReducer, useRef } from 'react';
import {
  createHighlighterCore,
  type GrammarState,
  type HighlighterCore,
  type LanguageInput,
  type LanguageRegistration,
  type ThemeInput,
} from 'shiki/core';
import { createJavaScriptRegexEngine } from 'shiki/engine/javascript';
import type { CodeBlockProps } from './index.js';
import { type Line, Lines, type Piece } from './lines.js';

export type { CodeBlockProps } from './index.js';

export interface HighlightOptions {
  /** A theme for light and one for dark pages. */
  themes: { light: ThemeInput; dark: ThemeInput };
  /**
   * Languages by name. Import them one by one, or pass `bundledLanguages` from `shiki/langs` for
   * all of them. A language is loaded when a block of code needs it.
   */
  languages: Record<string, LanguageInput>;
}

interface Colored {
  language: string;
  /** The finished lines, each with its line feed. */
  source: string;
  lines: Line[];
  state: GrammarState | undefined;
}

/**
 * Makes a component for the `highlight` prop that colors code with Shiki. A finished line is
 * colored once, however long the block gets.
 */
export function createHighlight(options: HighlightOptions): ComponentType<CodeBlockProps> {
  let highlighter: HighlighterCore | undefined;
  let start: Promise<HighlighterCore> | undefined;
  const loading = new Map<string, Promise<void>>();
  /** The names of the loaded languages in Shiki. */
  const ready = new Map<string, string>();

  function load(language: string): Promise<void> {
    let promise = loading.get(language);
    if (!promise) {
      start ??= Promise.all([options.themes.light, options.themes.dark].map(named)).then(
        async (themes) => {
          highlighter = await createHighlighterCore({
            themes: themes as ThemeInput[],
            langs: [],
            engine: createJavaScriptRegexEngine({ forgiving: true }),
          });
          return highlighter;
        },
      );
      promise = start.then(async (core) => {
        const input = options.languages[language] as LanguageInput;
        const module = await (typeof input === 'function' ? input() : input);
        const grammars = [
          ('default' in module ? module.default : module) as LanguageRegistration[],
        ];
        await core.loadLanguage(...grammars);
        // The languages inside of this one come first.
        ready.set(language, grammars.flat().at(-1)?.name ?? language);
      });
      loading.set(language, promise);
    }
    return promise;
  }

  const names = { light: '', dark: '' };
  async function named(theme: ThemeInput, i: number) {
    const module = await (typeof theme === 'function' ? theme() : theme);
    const value = 'default' in module ? module.default : module;
    names[i ? 'dark' : 'light'] = value.name ?? '';
    return value;
  }

  function color(core: HighlighterCore, language: string, line: string, state?: GrammarState) {
    const result = core.codeToTokens(line, {
      lang: language,
      themes: names,
      defaultColor: 'light',
      ...(state && { grammarState: state }),
    });
    const pieces: Piece[] = [];
    // A space has no color of its own. With the next word it needs no element.
    let space = '';
    for (const { content, htmlStyle } of result.tokens[0] ?? []) {
      const style = toStyle(htmlStyle as Record<string, string>);
      if (/\S/.test(content) || style.textDecoration) {
        pieces.push({ content: space + content, style });
        space = '';
      } else space += content;
    }
    if (space) pieces.push({ content: space });
    return { pieces, state: result.grammarState };
  }

  // biome-ignore lint/correctness/noComponentHookFactories: Called once, outside of components.
  return function Highlight({ code, language: name }: CodeBlockProps) {
    const language = name.toLowerCase();
    const known = Object.hasOwn(options.languages, language);
    const [, draw] = useReducer((count: number) => count + 1, 0);
    // Only what the text itself decides is kept, so a drawing that React throws away does no harm.
    const last = useRef<Colored>(undefined);
    useEffect(() => {
      if (!known || ready.has(language)) return;
      let mounted = true;
      // Code without colors is better than none, for example without a connection.
      load(language).then(
        () => mounted && draw(),
        () => loading.delete(language),
      );
      return () => {
        mounted = false;
      };
    }, [language, known]);

    const grammar = ready.get(language);
    if (!highlighter || !grammar) return <Plain code={code} />;
    let now = last.current;
    if (!now || now.language !== language || !code.startsWith(now.source))
      now = { language, source: '', lines: [], state: undefined };
    const end = code.lastIndexOf('\n') + 1;
    if (end > now.source.length) {
      const lines = now.lines.slice();
      let { state } = now;
      for (const line of code.slice(now.source.length, end - 1).split('\n')) {
        const result = color(highlighter, grammar, line, state);
        lines.push(result.pieces);
        state = result.state;
      }
      now = { language, source: code.slice(0, end), lines, state };
    }
    last.current = now;
    const rest = color(highlighter, grammar, code.slice(end), now.state).pieces;
    return <Lines lines={[...now.lines, rest]} />;
  };
}

/** `--shiki-light-font-style` is `fontStyle` in React. The variables for dark pages stay. */
function toStyle(style: Record<string, string>): CSSProperties {
  return Object.fromEntries(
    Object.entries(style).map(([key, value]) => {
      const name = key.replace('--shiki-light-', '');
      const camel = name.replace(/-(\w)/g, (_, char) => char.toUpperCase());
      return [name.startsWith('--') ? name : camel, value];
    }),
  );
}

/** Code in lines, without colors. */
export function Plain({ code }: { code: string }) {
  return <Lines lines={code.split('\n')} />;
}
