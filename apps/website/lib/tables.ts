import { must } from '@/lib/must';
import { count, digits } from './format';
import { pick } from './i18n';
import {
  characters,
  download,
  engines,
  grammar,
  type Library,
  libraryNames,
  memory,
  parserMemory,
  parsers,
  peak,
  react,
  result,
  stays,
  type TextName,
  textLabel,
} from './results';

/** A table of measurements. The page draws it, and the Markdown version of the page writes it. */
export interface Results {
  head: string[];
  rows: { name: string; note?: string; cells: string[]; best: boolean[]; group?: string }[];
}

const libraries: Library[] = ['deltadown-styled', 'streamdown', 'deltadown', 'streamdown-plain', 'react-markdown', 'markdown-to-jsx'];
const texts: TextName[] = ['answer', 'paragraph', 'code', 'list', 'table'];
/** The clock of the browser moves in steps of 5 µs. */
const clock = 0.005;
const names = libraries.map((library) => libraryNames[library]);

function row(name: string, values: number[], format: (n: number) => string = count, note?: string) {
  const least = Math.min(...values);
  return { name, note, cells: values.map(format), best: values.map((value) => value === least) };
}

export type Value = 'p50' | 'p95' | 'max' | 'total' | 'whole';
/** A time that was measured in the browser. */
export const time = (ms: number) => (ms < clock ? `< ${String(clock)}` : ms < 0.1 ? ms.toFixed(3) : digits(ms));

/** One value of the React measurement, for each text and library. */
export const reactTable = (locale: string, value: Value): Results => ({
  head: [pick(locale, { en: 'Milliseconds', zh: '毫秒' }), ...names],
  rows: texts.map((text) =>
    row(
      textLabel(text, locale),
      libraries.map((library) => result(text, library)[value]),
      time,
      pick(locale, { en: `${count(characters(text))} characters`, zh: `${count(characters(text))} 字符` }),
    ),
  ),
});

/** What each library adds to a page, without React. */
export const sizeTable = (locale: string): Results => {
  const sizes = libraries.map((library) => react.about.sizes[library]);
  return {
    head: [pick(locale, { en: 'Kilobytes, minified', zh: 'KB，压缩后的代码' }), ...names],
    rows: [
      row(pick(locale, { en: 'gzip, at first', zh: 'gzip，首次加载' }), sizes.map(({ gzip }) => gzip / 1000), (kB) => kB.toFixed(1)),
      row(pick(locale, { en: 'gzip, with what loads later', zh: 'gzip，加上之后加载的' }), sizes.map((size) => download(size) / 1000), (kB) => kB.toFixed(1)),
      row(pick(locale, { en: 'not compressed, at first', zh: '不经 gzip，首次加载' }), sizes.map(({ minified }) => Math.round(minified / 1000))),
    ],
  };
};

/** How often text that is already on screen is taken back. */
export const staysTable = (locale: string): Results => ({
  head: [pick(locale, { en: 'In one answer', zh: '一段回答里' }), ...names],
  rows: [
    row(pick(locale, { en: 'updates that take text back', zh: '收回文字的更新次数' }), libraries.map((library) => stays.results[library].updates)),
    row(pick(locale, { en: 'characters taken back', zh: '收回的字符数' }), libraries.map((library) => stays.results[library].characters)),
  ],
});

type Parser = keyof typeof parsers.results;

/** The 95th percentile of one write, without drawing. */
export function parserTable(locale: string): Results {
  const t = (en: string, zh: string) => pick(locale, { en, zh });
  const again = t('starts over', '从头解析');
  const incremental = t('incremental', '增量');
  const notes: Record<Parser, string[]> = {
    deltadown: [incremental, t('Marked tokens', 'Marked token')],
    marked: [again, t('Marked tokens', 'Marked token')],
    'markdown-it': [again, 'tokens'],
    remark: [again, 'mdast'],
    satteri: [again, t('HTML, from native code', 'HTML，原生代码')],
    'stream-markdown-parser': [incremental, t('nodes', '节点')],
    '@incremark/core': [incremental, 'mdast'],
    '@lezer/markdown': [incremental, t('positions in the text', '文字里的位置')],
    'streaming-markdown': [incremental, t('calls to a renderer', '对渲染器的调用')],
  };
  const { cases, sizes } = parsers.about;
  const p95 = (id: Parser, at: string) => must((parsers.results[id].times as Record<string, { p95: number }>)[at]).p95;
  // Native code is neither in the size nor on the heap.
  const native = (id: Parser) => !(id in sizes);
  const values = (id: Parser) => [
    ...cases.map((at) => p95(id, at)),
    ...(native(id) ? [Infinity, Infinity, Infinity] : [parserMemory.results[id].created, parserMemory.results[id].kept, download(sizes[id as keyof typeof sizes])]),
  ];
  const cells = (id: Parser) =>
    values(id).map((value, i) => {
      if (value === Infinity) return t('native', '原生');
      if (i < cases.length) return digits(value);
      return i === cases.length + 2 ? `${(value / 1000).toFixed(1)} kB` : megabytes(value);
    });
  const complete = (id: Parser) => Object.values(grammar[id]).every(Boolean);
  const all = Object.keys(parsers.results) as Parser[];
  return {
    head: [
      t('Milliseconds', '毫秒'),
      ...cases.map((at) => (at === 'table' ? t('100-row table', '100 行表格') : t(`${count(Number(at))} characters`, `${count(Number(at))} 字符`))),
      t('allocated', '内存分配'),
      t('kept', '写完留存'),
      'gzip',
    ],
    // Those that do less are compared with each other.
    rows: [true, false].flatMap((whole) => {
      const ids = all.filter((id) => complete(id) === whole);
      const least = must(values(must(ids[0]))).map((_, i) => Math.min(...ids.map((id) => must(values(id)[i]))));
      return ids.map((id) => ({
        name: id,
        note: notes[id].join(t(', ', '，')),
        cells: cells(id),
        best: values(id).map((value, i) => value === least[i]),
        group: whole
          ? t('Links and columns complete', '能判断链接定义和表格对齐')
          : t('Links or columns left to the application', '不判断链接定义或表格对齐'),
      }));
    }),
  };
}

const megabytes = (bytes: number) => {
  const mb = bytes / 1e6;
  return `${mb < 10 ? mb.toFixed(1) : count(Math.round(mb))} MB`;
};

/** The memory for one long plan in the page. */
export function memoryTable(locale: string): Results {
  const found = memory.results.filter((result) => result.locale === pick(locale, { en: 'en', zh: 'zh' }));
  return {
    head: [pick(locale, { en: 'For the whole plan', zh: '写完整份计划' }), ...found.map(({ library }) => libraryNames[library as Library])],
    rows: [
      row(pick(locale, { en: 'allocated while it is written', zh: '过程中一共分配' }), found.map(({ created }) => created), megabytes),
      row(
        pick(locale, { en: 'at the peak', zh: '最高时占着' }),
        found.map(({ library }) => must(peak.results.find((result) => result.library === library && result.locale === found[0]?.locale)).peak),
        megabytes,
      ),
      row(pick(locale, { en: 'kept afterwards', zh: '写完后还占着' }), found.map(({ kept }) => kept), megabytes),
    ],
  };
}

/** One write in each engine, next to reading all text again. */
export const engineTable = (locale: string): Results => ({
  head: pick(locale, {
    en: ['Milliseconds, 95th percentile', 'one write', 'all text again'],
    zh: ['毫秒，第 95 百分位', '写入一次', '从头解析'],
  }),
  rows: engines.results.map(({ engine, version, write, again }) => row(engine, [write.p95, again.p95], digits, version)),
});

const cell = (text: string) => text.replaceAll('|', '\\|');

export const toMarkdown = ({ head, rows }: Results) =>
  [
    head,
    head.map((_, i) => (i ? '---:' : '---')),
    ...rows.flatMap(({ name, note, cells, group }, i) => [
      ...(group && group !== rows[i - 1]?.group ? [[`**${group}**`, ...cells.map(() => '')]] : []),
      [note ? `${name} (${note})` : name, ...cells],
    ]),
  ]
    .map((cells) => `| ${cells.map(cell).join(' | ')} |`)
    .join('\n');
