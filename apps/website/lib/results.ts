import colorResults from '@/data/colors.json';
import engineResults from '@/data/engines.json';
import grammarResults from '@/data/grammar.json';
import memoryResults from '@/data/memory.json';
import parserMemoryResults from '@/data/parser-memory.json';
import parserResults from '@/data/parsers.json';
import peakResults from '@/data/peak.json';
import reactResults from '@/data/react.json';
import stayResults from '@/data/stays.json';
import storyResults from '@/data/story.json';
import { pick } from './i18n';

export type Library = 'deltadown' | 'deltadown-styled' | 'streamdown' | 'streamdown-plain' | 'react-markdown' | 'markdown-to-jsx';
export type TextName = 'answer' | 'list' | 'table' | 'code' | 'paragraph';

export const libraryNames: Record<Library, string> = {
  deltadown: '@deltadown/react',
  'deltadown-styled': '@deltadown/react/ui',
  streamdown: 'Streamdown',
  'streamdown-plain': 'streamdown/core',
  'react-markdown': 'react-markdown',
  'markdown-to-jsx': 'markdown-to-jsx',
};

export const react = reactResults;
export const colors = colorResults;
export const engines = engineResults;
export const grammar = grammarResults;
export const memory = memoryResults;
export const parserMemory = parserMemoryResults;
export const parsers = parserResults;
export const peak = peakResults;
export const stays = stayResults;
export const story = storyResults;

interface Size {
  gzip: number;
  later?: { gzip: number };
}

/** What a library loads at first and later by itself, compressed, in bytes. */
export const download = (size: Size) => size.gzip + (size.later?.gzip ?? 0);

export function result(text: TextName, library: Library) {
  const found = react.results.find((r) => r.text === text && r.library === library);
  if (!found) throw new Error(`No result for ${text} and ${library}`);
  return found;
}

/**
 * How many times faster than Streamdown, over all texts, when both draw buttons, line numbers and
 * HTML. Rounded down with 5% to spare, because two runs differ by up to that much.
 */
export function range() {
  const times = Object.keys(react.about.texts).map(
    (text) => (0.95 * result(text as TextName, 'streamdown').total) / result(text as TextName, 'deltadown-styled').total,
  );
  const round = (n: number) => (n < 10 ? Math.floor(n) : n < 100 ? Math.floor(n / 5) * 5 : Math.floor(n / 50) * 50);
  return { least: String(round(Math.min(...times))), most: String(round(Math.max(...times))) };
}

export const characters = (text: TextName) => react.about.texts[text].characters;

export const textLabel = (text: TextName, locale: string): string =>
  pick(locale, {
    en: {
      answer: 'An answer',
      list: 'A list of 100 items',
      table: 'A table of 100 rows',
      code: 'A code block of 200 lines',
      paragraph: 'One long paragraph',
    },
    zh: {
      answer: '一段普通回答',
      list: '100 项的列表',
      table: '100 行的表格',
      code: '200 行的代码块',
      paragraph: '一个长段落',
    },
  })[text];
