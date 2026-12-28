import { Platform, type TextStyle, type ViewStyle } from 'react-native';

/** The parts that you can style. Your styles are added to the ones that are there. */
export interface MarkdownStyles {
  /** Around the whole answer. `gap` is the space between blocks. */
  root?: ViewStyle;
  /** All text. */
  text?: TextStyle;
  h1?: TextStyle;
  h2?: TextStyle;
  h3?: TextStyle;
  h4?: TextStyle;
  h5?: TextStyle;
  h6?: TextStyle;
  strong?: TextStyle;
  em?: TextStyle;
  del?: TextStyle;
  a?: TextStyle;
  /** Code inside of a line. */
  code?: TextStyle;
  /** The box around a block of code. */
  pre?: ViewStyle;
  /** The text in a block of code. */
  preText?: TextStyle;
  blockquote?: ViewStyle;
  list?: ViewStyle;
  /** An item: its marker and its content next to each other. */
  item?: ViewStyle;
  /** The bullet or the number. */
  marker?: TextStyle;
  itemContent?: ViewStyle;
  /** The box of a task. */
  checkbox?: ViewStyle;
  hr?: ViewStyle;
  table?: ViewStyle;
  tr?: ViewStyle;
  /** A cell. `width` is the least width of a column. */
  td?: ViewStyle;
  /** The text of a cell in the first row. */
  th?: TextStyle;
}

export type Look = Required<MarkdownStyles>;

const mono = Platform.select({ ios: 'Menlo', default: 'monospace' });

/** The look before your own styles. */
export function look(dark: boolean): Look {
  const [text, line, box] = dark
    ? (['#f4f4f5', '#3f3f46', '#27272a'] as const)
    : (['#18181b', '#d4d4d8', '#f4f4f5'] as const);
  return {
    root: { gap: 12 },
    text: { color: text, fontSize: 16, lineHeight: 24 },
    h1: { fontSize: 24, lineHeight: 32, fontWeight: '700' },
    h2: { fontSize: 21, lineHeight: 28, fontWeight: '700' },
    h3: { fontSize: 18, lineHeight: 26, fontWeight: '600' },
    h4: { fontWeight: '600' },
    h5: { fontWeight: '600' },
    h6: { fontWeight: '600' },
    strong: { fontWeight: '700' },
    em: { fontStyle: 'italic' },
    del: { textDecorationLine: 'line-through' },
    a: { textDecorationLine: 'underline' },
    code: { fontFamily: mono, fontSize: 14, backgroundColor: box },
    pre: { backgroundColor: box, borderRadius: 8, padding: 12 },
    preText: { fontFamily: mono, fontSize: 14, lineHeight: 21 },
    blockquote: { borderLeftWidth: 3, borderColor: line, paddingLeft: 12, gap: 8 },
    list: { gap: 6 },
    item: { flexDirection: 'row', gap: 8 },
    marker: { minWidth: 16, fontVariant: ['tabular-nums'] },
    itemContent: { flex: 1, gap: 6 },
    checkbox: {
      width: 16,
      height: 16,
      marginTop: 4,
      borderWidth: 1.5,
      borderRadius: 4,
      borderColor: text,
      alignItems: 'center',
      justifyContent: 'center',
    },
    hr: { height: 1, backgroundColor: line },
    table: { flexGrow: 1 },
    tr: { flexDirection: 'row', borderBottomWidth: 1, borderColor: line },
    td: { width: 120, flexGrow: 1, paddingVertical: 8, paddingRight: 12 },
    th: { fontWeight: '600' },
  };
}
