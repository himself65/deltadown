/* oxlint-disable @eslint-react/no-array-index-key -- A stream replaces and adds parts in place. */
import type { MarkdownOptions } from 'deltadown';
import {
  type CodeBlockProps,
  createView,
  type ElementView,
  type MathProps,
  type View as Part,
  type TagProps,
  type ViewSettings,
} from 'deltadown/view';
import {
  Children,
  type ComponentType,
  createContext,
  Fragment,
  isValidElement,
  memo,
  type ReactNode,
  use,
  useCallback,
  useEffect,
  useMemo,
  useRef,
} from 'react';
import {
  Linking,
  type TextProps as NativeTextProps,
  ScrollView,
  type StyleProp,
  Text,
  type TextStyle,
  useColorScheme,
  View,
  type ViewStyle,
} from 'react-native';
import { createJoin, type JoinedLine, joinLimit, sameEntries } from './join.js';
import {
  belongTo,
  blank,
  group,
  inLine,
  isElement,
  label,
  plain,
  readItem,
  readList,
} from './parts.js';
import { type Look, look, type MarkdownStyles } from './styles.js';

export { html } from 'deltadown/view';
export type { CodeBlockProps, MarkdownOptions, MarkdownStyles, MathProps, Part, TagProps };

/** What a component for pictures gets. The address is checked. */
export interface ImageProps {
  src: string;
  alt: string;
  title: string | undefined;
}

/** What a component for links gets. The address has a safe protocol, or none. */
export interface LinkProps {
  href: string;
  title: string | undefined;
  /** The text of the link without its format. */
  text: string;
  children: ReactNode;
  /** Opens the link, with `onLinkPress` if it is there. */
  onPress: () => void;
}

export interface TableCell {
  /** The text of the cell without its format. */
  text: string;
  align: 'left' | 'center' | 'right' | 'justify' | undefined;
  /** How many columns the cell takes. More than one only in HTML. */
  span: number;
  /** What to draw: the content of a `Text`, or views if `block`. */
  children: ReactNode;
  block: boolean;
}

/** What a component for tables gets. A row that did not change is the same object as before. */
export interface TableProps {
  /** Empty for a table in HTML without one. */
  header: readonly TableCell[];
  rows: readonly (readonly TableCell[])[];
}

/** A line of a text that several blocks share. The text is `breaks`, `prefix` and `children` of each. */
export interface TextLine {
  /** The line breaks in front of it. The second one is an empty line as space between blocks. */
  breaks: '' | '\n' | '\n\n';
  /** The height of that empty line, or 0. */
  space: number;
  /** The indent and the marker in front of the words, such as `   • `. */
  prefix: string;
  /** The name of a heading. */
  heading: 'h1' | 'h2' | 'h3' | 'h4' | 'h5' | 'h6' | undefined;
  /** The words: strings and elements, with what `part` returned in fragments. */
  children: readonly ReactNode[];
}

/** What a component for text gets. */
export interface TextProps
  extends Pick<
    NativeTextProps,
    'accessibilityRole' | 'children' | 'onPress' | 'selectable' | 'style'
  > {
  /** Whether it is a part of another text. */
  nested: boolean;
  /**
   * The lines in `children`, only for a text that `joinText` made. For native views that need to
   * know where a line or its words begin. A line that did not change is the same object as before.
   */
  lines?: readonly TextLine[] | undefined;
}

/** Your components in place of the ones that are there. */
export interface Components {
  /** A link. It stands in a line, so use `Text`. */
  a?: ComponentType<LinkProps>;
  /** A whole table. */
  table?: ComponentType<TableProps>;
  /** All text, in place of `Text`. Such as one with native handles for a selection. */
  text?: ComponentType<TextProps>;
  /** A whole block of code. */
  codeBlock?: ComponentType<CodeBlockProps>;
  /** A formula. Needs `options.math`. */
  math?: ComponentType<MathProps>;
  /** A picture. Without it there is only the text of the picture. */
  img?: ComponentType<ImageProps>;
}

export interface MarkdownProps {
  /** The complete text so far. */
  children: string;
  /** True by default. Pass `false` with the last text. */
  streaming?: boolean | undefined;
  /** The grammar, as for `createIncrementalLexer`. Compared by value. */
  options?: MarkdownOptions | undefined;
  /**
   * Components for your own tags, by name. One that is alone in its paragraph can be as wide as
   * the answer. Others are part of a line.
   */
  tags?: Record<string, ComponentType<TagProps>> | undefined;
  /**
   * Draws the component of a tag from the end of its name on, with `pending` and the attributes
   * that are complete. Without it, nothing is drawn until the opening tag is complete.
   */
  pendingTags?: boolean | undefined;
  components?: Components | undefined;
  /** Added to the styles that are there. Compared by value. */
  styles?: MarkdownStyles | undefined;
  /** The colors. By default those of the system. */
  colorScheme?: 'light' | 'dark' | undefined;
  /** Opens a link. By default the system does, and links without a protocol do nothing. */
  onLinkPress?: ((href: string) => void) | undefined;
  /** Lets readers select text. */
  selectable?: boolean | undefined;
  /**
   * Puts paragraphs, headings and lists that follow each other in one text, so that a selection
   * can go across them.
   */
  joinText?: boolean | undefined;
  /**
   * Draws any block, item of a list or part of a line. What it returns `undefined` for is drawn as
   * usual. `draw` is for the children of the part.
   */
  part?: DrawPart | undefined;
  /** Pass `html` from this package to draw the HTML in the text. Without it, HTML is text. */
  html?: ViewSettings['html'];
}

export type DrawPart = (
  part: Part,
  draw: (parts: readonly Part[]) => ReactNode,
) => ReactNode | undefined;

interface Settings {
  look: Look;
  tags: Record<string, ComponentType<TagProps>> | undefined;
  components: Components | undefined;
  selectable: boolean;
  /** Links without a protocol can be opened too. */
  opensAll: boolean;
  open: (href: string) => void;
  Words: ComponentType<TextProps>;
  /** What the application draws for a part. */
  own: (part: Part) => ReactNode | undefined;
  /** The cells of a row, for a table of the application. */
  cells: (row: ElementView) => TableCell[];
  /** The lines of blocks that can share a text. */
  join: ((part: Part | Part[]) => JoinedLine[] | null) | undefined;
  /** A line as it is drawn. */
  line: (line: JoinedLine, first: boolean, gap: ViewStyle['gap']) => TextLine;
}

const SettingsContext = createContext<Settings | null>(null);

function useSettings(): Settings {
  const settings = use(SettingsContext);
  if (!settings) throw new Error('This part is only for <Markdown>.');
  return settings;
}

/** Draws Markdown that is still arriving. What did not change is not drawn again. */
export function Markdown(props: MarkdownProps): ReactNode {
  const { children, streaming = true, options, onLinkPress, selectable = false, html } = props;
  const { joinText = false, part, pendingTags = false } = props;
  const system = useColorScheme();
  const dark = (props.colorScheme ?? system) === 'dark';
  const tags = useSame(props.tags);
  const components = useSame(props.components);

  // Both are small and often written in place, so they are compared by value.
  const grammar = JSON.stringify([options ?? {}, Object.keys(tags ?? {})]);
  const own = JSON.stringify(props.styles ?? {});
  const images = Boolean(components?.img);
  const view = useMemo(() => {
    const [options, tags] = JSON.parse(grammar) as [MarkdownOptions, string[]];
    return createView({ options, tags, pendingTags, images, html });
  }, [grammar, pendingTags, images, html]);
  const parts = useMemo(() => view.update(children, streaming), [view, children, streaming]);

  const openRef = useRef(onLinkPress);
  useEffect(() => {
    openRef.current = onLinkPress;
  });
  const open = useCallback((href: string) => {
    if (openRef.current) openRef.current(href);
    // There may be no app for the address, such as a phone number on a tablet.
    else Linking.openURL(href).catch(() => undefined);
  }, []);
  const opensAll = Boolean(onLinkPress);
  // oxlint-disable-next-line react/refs -- Only a press reads the ref, not the drawing.
  const settings = useMemo<Settings>(() => {
    const styles = look(dark) as unknown as Record<string, object>;
    for (const [name, style] of Object.entries(JSON.parse(own) as Record<string, object>))
      styles[name] = { ...styles[name], ...style };
    const drawn = new WeakMap<Part, { node: ReactNode | undefined }>();
    const rows = new WeakMap<ElementView, TableCell[]>();
    const lines = new WeakMap<readonly Part[], TextLine>();
    const ownPart = (one: Part) => {
      if (!part) return undefined;
      let known = drawn.get(one);
      if (!known) {
        known = { node: part(one, (parts) => drawInside(one, parts, settings)) };
        drawn.set(one, known);
      }
      return known.node;
    };
    const settings: Settings = {
      look: styles as unknown as Look,
      tags,
      components,
      selectable,
      opensAll,
      open,
      // The native side leaves out `nested`, which it does not know.
      Words: components?.text ?? (Text as ComponentType<TextProps>),
      own: ownPart,
      cells: (row) => {
        const known = rows.get(row);
        if (known) return known;
        const cells = row.children.filter(isElement).map((cell) => ({
          ...readCell(cell),
          text: label(cell.children),
          children: draw(cell.children, settings),
          block: !cell.children.every(inLine),
        }));
        rows.set(row, cells);
        return cells;
      },
      join: joinText
        ? createJoin(
            (one) => ownPart(one) !== undefined,
            (one) => isAlone(one, tags, components),
          )
        : undefined,
      line: (line, first, gap) => {
        const next = readLine(line, first, gap ?? settings.look.root.gap, settings);
        const last = lines.get(line.parts);
        if (
          last?.prefix === next.prefix &&
          last.breaks === next.breaks &&
          last.space === next.space &&
          last.heading === next.heading
        )
          return last;
        const made = { ...next, children: last?.children ?? inline(line.parts, settings) };
        lines.set(line.parts, made);
        return made;
      },
    };
    return settings;
  }, [dark, own, tags, components, selectable, opensAll, open, joinText, part]);

  return (
    <SettingsContext value={settings}>
      <View style={settings.look.root}>
        <Blocks parts={parts} />
      </View>
    </SettingsContext>
  );
}

/* oxlint-disable react/refs -- The result depends only on the values so far, so a render that React throws away does no harm. */
/** Keeps the previous object while its entries are the same. */
function useSame<T extends object | undefined>(next: T): T {
  const lastRef = useRef(next);
  if (next === lastRef.current) return next;
  const before = Object.entries(lastRef.current ?? {});
  const now = new Map<string, unknown>(Object.entries(next ?? {}));
  if (before.length !== now.size || before.some(([key, value]) => now.get(key) !== value))
    lastRef.current = next;
  return lastRef.current;
}
/* oxlint-enable react/refs */

/** A card can be as wide as the answer, but only outside of text. */
const isAlone = (part: Part, tags: Settings['tags'], components: Settings['components']) =>
  part.kind === 'tag'
    ? Boolean(tags?.[part.props.name])
    : part.kind === 'element' && part.name === 'img' && Boolean(components?.img);

/**
 * Reuse the elements at unchanged positions, including their keys. Each parent keeps just its
 * last mapping. Return a fresh array because React or the application can still hold the old one.
 */
function mapChildren<T, U>(draw: (one: T, i: number) => U, same = (a: T, b: T) => a === b) {
  let before: readonly T[] = [];
  let previous: U[] = [];
  return (next: readonly T[]): U[] => {
    const now = next.map((one, i) => {
      const last = before[i];
      const child = previous[i];
      return last !== undefined && child !== undefined && same(last, one) ? child : draw(one, i);
    });
    before = next;
    previous = now;
    return now;
  };
}

interface BlocksProps {
  parts: readonly Part[];
  /** The space between them, if it is not that of the answer. */
  gap?: ViewStyle['gap'];
}

/** Blocks one below the other. Parts between them that can stand in a line share one. */
function Blocks({ parts, gap }: BlocksProps): ReactNode {
  const settings = useSettings();
  const { join } = settings;
  type BlockGroup = Part | Part[] | { lines: JoinedLine[]; length: number };
  const show = useMemo(
    () =>
      mapChildren<BlockGroup, ReactNode>((one, i) => {
        if (Array.isArray(one)) return <Line key={i} parts={one} />;
        if ('lines' in one) return <Lines key={i} lines={one.lines} gap={gap} />;
        const node = settings.own(one);
        return node === undefined ? (
          <Block key={i} part={one} />
        ) : (
          <Fragment key={i}>{inPlace(node, settings)}</Fragment>
        );
      }),
    [gap, settings],
  );
  const groups = group(parts);
  if (!join) return show(groups);
  const drawn: BlockGroup[] = [];
  for (const one of groups) {
    const lines = join(one);
    if (!lines) {
      drawn.push(one);
      continue;
    }
    for (const line of lines) {
      const last = drawn.at(-1);
      if (last && 'lines' in last && last.length + line.length <= joinLimit) {
        last.lines.push(line);
        last.length += line.length;
      } else {
        drawn.push({ lines: [line], length: line.length });
      }
    }
  }
  return show(drawn);
}

interface LinesProps {
  lines: readonly JoinedLine[];
  gap: ViewStyle['gap'];
}

/** Several blocks in one text. */
const Lines = memo(
  function Lines({ lines, gap }: LinesProps): ReactNode {
    const { look, selectable, Words, line } = useSettings();
    // Screen readers may not look for headings inside of a text.
    const title = lines.length === 1 && Boolean(lines[0]?.heading);
    const show = useMemo(
      () =>
        mapChildren((one: JoinedLine, i) => {
          const shown = line(one, i === 0, gap);
          return { line: shown, node: <OneLine key={i} line={shown} title={title} /> };
        }),
      [line, gap, title],
    );
    const shown = show(lines);
    // `Text` would hand them to the native side.
    const own = Words !== Text && { lines: shown.map((one) => one.line) };
    return (
      <Words
        style={look.text}
        selectable={selectable}
        nested={false}
        {...own}
        {...(title && { accessibilityRole: 'header' })}
      >
        {shown.map((one) => one.node)}
      </Words>
    );
  },
  (last, next) => last.gap === next.gap && sameEntries(last.lines, next.lines),
);

/** What is around the words of a line. */
function readLine(
  { heading, marker, depth, close }: JoinedLine,
  first: boolean,
  gap: ViewStyle['gap'],
  { look }: Settings,
): Omit<TextLine, 'children'> {
  const height = close ? look.list.gap : gap;
  const space = !first && typeof height === 'number' && height > 0 ? height : 0;
  const indent = '   '.repeat(Math.max(0, depth - (marker === undefined ? 0 : 1)));
  return {
    breaks: first ? '' : space ? '\n\n' : '\n',
    space,
    prefix: marker === undefined ? indent : `${indent}${marker} `,
    heading,
  };
}

interface OneLineProps {
  line: TextLine;
  /** The text around it is already a heading. */
  title: boolean;
}

const OneLine = memo(function OneLine({ line, title }: OneLineProps): ReactNode {
  const { look, Words } = useSettings();
  const { breaks, space, prefix, heading, children } = line;
  return (
    <>
      {breaks && <Words nested>{'\n'}</Words>}
      {space > 0 && (
        // A text has no space between its paragraphs, but an empty line is as high as its text asks.
        <Words style={{ fontSize: 1, lineHeight: space }} nested>
          {'\n'}
        </Words>
      )}
      {prefix && (
        <Words style={look.marker} nested>
          {prefix}
        </Words>
      )}
      <Words
        style={heading && look[heading]}
        nested
        {...(heading && !title && { accessibilityRole: 'header' as const })}
      >
        {children}
      </Words>
    </>
  );
});

/** What an application draws with the children of a part. */
function drawInside(one: Part, parts: readonly Part[], settings: Settings): ReactNode {
  if (!parts.length || !belongTo(one, parts)) return draw(parts, settings);
  // Items need their markers, and cells their rows.
  const whole = { ...one, children: [...parts] };
  return one.name === 'table' ? <Table table={whole} /> : <List list={whole} />;
}

/** Whether a native view could not hold this, because it is a part of a line. */
const isWords = (node: ReactNode, settings: Settings): boolean =>
  // oxlint-disable-next-line @eslint-react/no-children-to-array -- It only looks at them.
  Children.toArray(node).some((child) => {
    if (!isValidElement<{ children?: ReactNode; part: Part }>(child)) return true;
    if (child.type === Inside)
      return !isAlone(child.props.part, settings.tags, settings.components);
    return child.type === Fragment && isWords(child.props.children, settings);
  });

/** What the application drew for a part between blocks. */
function inPlace(node: ReactNode, settings: Settings): ReactNode {
  if (!isWords(node, settings)) return node;
  const { look, selectable, Words } = settings;
  return (
    <Words style={look.text} selectable={selectable} nested={false}>
      {node}
    </Words>
  );
}

/** The children of a part that can be anywhere. */
const draw = (parts: readonly Part[], settings: Settings): ReactNode =>
  parts.every(inLine) ? inline(parts, settings) : <Blocks parts={parts} />;

interface LineProps {
  parts: readonly Part[];
  style?: StyleProp<TextStyle>;
  heading?: boolean;
}

/** A paragraph, or other text that wraps. */
function Line({ parts, style, heading = false }: LineProps): ReactNode {
  const settings = useSettings();
  const { look, selectable, tags, components, Words } = settings;
  const shown = parts.filter((part) => !blank(part));
  const [only] = shown;
  if (!only) return null;
  if (shown.length === 1 && isAlone(only, tags, components)) {
    const alone = inline(shown, settings);
    if (!isWords(alone, settings)) return alone;
  }
  return (
    <Words
      style={[look.text, style]}
      selectable={selectable}
      nested={false}
      {...(heading && { accessibilityRole: 'header' })}
    >
      {inline(parts, settings)}
    </Words>
  );
}

const Block = memo(function Block({ part }: { part: Part }): ReactNode {
  const { look, components } = useSettings();
  if (part.kind === 'code') {
    const Code = components?.codeBlock;
    return Code ? <Code {...part.props} /> : <Pre>{part.props.code}</Pre>;
  }
  if (part.kind === 'math') {
    const Formula = components?.math;
    return Formula ? <Formula {...part.props} /> : <Blocks parts={part.children} />;
  }
  if (part.kind !== 'element') return null;

  const { name, children } = part;
  switch (name) {
    case 'h1':
    case 'h2':
    case 'h3':
    case 'h4':
    case 'h5':
    case 'h6':
      return <Line parts={children} style={look[name]} heading />;
    case 'p':
      return <Blocks parts={children} />;
    case 'pre':
      return <Pre>{plain(children).replace(/\n$/, '')}</Pre>;
    case 'hr':
      return <View style={look.hr} />;
    case 'ul':
    case 'ol':
      return <List list={part} />;
    case 'table':
      return <Table table={part} />;
    case 'blockquote':
      return (
        <View style={look.blockquote}>
          <Blocks parts={children} gap={look.blockquote.gap} />
        </View>
      );
    default:
      return (
        <View style={look.root}>
          <Blocks parts={children} />
        </View>
      );
  }
});

/** Code keeps its lines, so it scrolls to the side. */
function Pre({ children }: { children: string }): ReactNode {
  const { look, selectable, Words } = useSettings();
  return (
    <View style={look.pre}>
      <ScrollView horizontal>
        <Words style={[look.text, look.preText]} selectable={selectable} nested={false}>
          {children}
        </Words>
      </ScrollView>
    </View>
  );
}

function List({ list }: { list: ElementView }): ReactNode {
  const settings = useSettings();
  const { look } = settings;
  const show = useMemo(
    () =>
      mapChildren(
        ({ item, marker }: { item: Part; marker: string }, i) => {
          const node = settings.own(item);
          return node === undefined ? (
            <Item key={i} item={item} marker={marker} />
          ) : (
            <Fragment key={i}>{inPlace(node, settings)}</Fragment>
          );
        },
        (a, b) => a.item === b.item && a.marker === b.marker,
      ),
    [settings],
  );
  return <View style={look.list}>{show(readList(list))}</View>;
}

const Item = memo(function Item({ item, marker }: { item: Part; marker: string }): ReactNode {
  const { look, selectable, Words } = useSettings();
  const { checked, parts } = readItem(item);
  return (
    <View style={look.item}>
      {checked === undefined ? (
        // Native text views leave text that is not selectable to `Text`, which places it higher.
        <Words style={[look.text, look.marker]} selectable={selectable} nested={false}>
          {marker}
        </Words>
      ) : (
        <View
          style={look.checkbox}
          accessible
          accessibilityRole="checkbox"
          accessibilityState={{ checked, disabled: true }}
        >
          {checked && (
            <Words style={[look.text, tick]} nested={false}>
              ✓
            </Words>
          )}
        </View>
      )}
      <View style={look.itemContent}>
        <Blocks parts={parts} gap={look.itemContent.gap} />
      </View>
    </View>
  );
});

const tick: TextStyle = { fontSize: 11, lineHeight: 13, fontWeight: '700' };

/** Wide tables scroll to the side. All columns have the same width, so new rows move nothing. */
function Table({ table }: { table: ElementView }): ReactNode {
  const { components, cells } = useSettings();
  const sections = table.children.filter(isElement);
  const caption = sections.find(({ name }) => name === 'caption');
  const rows = sections.flatMap(({ children }) =>
    children.filter(isElement).filter(({ name }) => name === 'tr'),
  );
  const Own = components?.table;
  const header =
    Own && rows[0]?.children.every((cell) => !isElement(cell) || cell.name === 'th')
      ? rows[0]
      : undefined;
  return (
    <>
      {caption && <Blocks parts={caption.children} />}
      {Own ? (
        <Own
          header={header ? cells(header) : []}
          rows={(header ? rows.slice(1) : rows).map(cells)}
        />
      ) : (
        <Rows rows={rows} />
      )}
    </>
  );
}

function Rows({ rows }: { rows: readonly ElementView[] }): ReactNode {
  const { look } = useSettings();
  const show = useMemo(() => mapChildren((row: ElementView, i) => <Row key={i} row={row} />), []);
  return (
    <ScrollView horizontal contentContainerStyle={grow}>
      <View style={look.table}>{show(rows)}</View>
    </ScrollView>
  );
}

const grow = { flexGrow: 1 };

const Row = memo(function Row({ row }: { row: ElementView }): ReactNode {
  const { look } = useSettings();
  return (
    <View style={look.tr}>
      {row.children.filter(isElement).map((cell, i) => (
        <Cell key={i} cell={cell} />
      ))}
    </View>
  );
});

const Cell = memo(function Cell({ cell }: { cell: ElementView }): ReactNode {
  const { look } = useSettings();
  const { name, children } = cell;
  const { span, align } = readCell(cell);
  const { width } = look.td;
  const wide = span > 1 && {
    flexGrow: span,
    width: typeof width === 'number' ? width * span : width,
  };
  return (
    <View style={[look.td, wide]}>
      {children.every(inLine) ? (
        <Line parts={children} style={[name === 'th' && look.th, align && { textAlign: align }]} />
      ) : (
        <Blocks parts={children} />
      )}
    </View>
  );
});

function readCell({ props }: ElementView): Pick<TableCell, 'align' | 'span'> {
  const align = /^text-align:(left|right|center|justify)$/.exec(String(props.style))?.[1];
  return { span: Number(props.colspan ?? 1), align: align as TableCell['align'] };
}

/**
 * Parts of a line. Words are strings, never components that return strings: a native text other
 * than `Text` may only find those that it gets itself.
 */
function inline(parts: readonly Part[], settings: Settings): ReactNode[] {
  return parts.flatMap((part, i) => {
    const own = settings.own(part);
    const nodes = own === undefined ? words(part, settings) : own;
    if (typeof nodes === 'string') return nodes;
    if (nodes === undefined) return [<Inside key={i} part={part} />];
    // oxlint-disable-next-line @eslint-react/no-children-to-array -- Strings have to stay apart.
    return Children.toArray(nodes).map((child, j) =>
      isValidElement(child) ? (
        <Fragment key={`${String(i)}.${String(j)}`}>{child}</Fragment>
      ) : (
        child
      ),
    );
  });
}

const digits = '⁰¹²³⁴⁵⁶⁷⁸⁹';

/** A part that is only words, or adds nothing to those inside of it. `undefined` for all others. */
function words(part: Part, settings: Settings): string | ReactNode[] | undefined {
  const { tags, components, opensAll } = settings;
  // A line break in the source is a space, as in HTML.
  if (part.kind === 'text') return part.text.replace(/[ \t]*\n[ \t]*/g, ' ');
  const { children } = part;
  if (part.kind === 'tag') return tags?.[part.props.name] ? undefined : inline(children, settings);
  if (part.kind === 'math') return components?.math ? undefined : inline(children, settings);
  if (part.kind === 'code') return inline(children, settings);
  const { name, props } = part;
  switch (name) {
    case 'br':
      return '\n';
    case 'input':
      return props.checked ? '☑' : '☐';
    case 'img':
      return components?.img ? undefined : String(props.alt ?? '');
    case 'a':
      return components?.a || opensAll || /^[a-z][a-z\d+.-]*:/i.test(String(props.href))
        ? undefined
        : inline(children, settings);
    case 'sup': {
      // Native text cannot raise a part of a line. The number of a note has digits for that. It
      // is no link: there is no page to jump in.
      const text = plain(children);
      return /^\d+$/.test(text)
        ? text.replace(/\d/g, (digit) => digits.charAt(Number(digit)))
        : undefined;
    }
    default:
      return styleOf(name, settings.look) ? undefined : inline(children, settings);
  }
}

function styleOf(name: string, look: Look): TextStyle | undefined {
  switch (name) {
    case 'strong':
    case 'b':
      return look.strong;
    case 'em':
    case 'i':
    case 'cite':
    case 'dfn':
    case 'var':
      return look.em;
    case 'del':
    case 's':
      return look.del;
    case 'code':
    case 'kbd':
    case 'samp':
      return look.code;
    case 'u':
    case 'ins':
      return { textDecorationLine: 'underline' };
    case 'sub':
    case 'small':
    case 'sup':
      return { fontSize: 12 };
    default:
      return undefined;
  }
}

/** A part of a line that is more than words. */
const Inside = memo(function Inside({ part }: { part: Part }): ReactNode {
  const settings = useSettings();
  const { look, tags, components, open, Words } = settings;
  if (part.kind === 'text' || part.kind === 'code') return null;
  if (part.kind === 'tag') {
    const Tag = tags?.[part.props.name];
    return Tag && <Tag {...part.props} />;
  }
  if (part.kind === 'math') {
    const Formula = components?.math;
    return Formula && <Formula {...part.props} />;
  }
  const { name, props, children } = part;
  const title = props.title ? String(props.title) : undefined;
  const Picture = components?.img;
  if (name === 'img')
    return (
      Picture && <Picture src={String(props.src)} alt={String(props.alt ?? '')} title={title} />
    );
  if (name !== 'a')
    return (
      <Words style={styleOf(name, look)} nested>
        {inline(children, settings)}
      </Words>
    );
  const href = String(props.href);
  const press = () => {
    open(href);
  };
  const Own = components?.a;
  if (Own)
    return (
      <Own href={href} title={title} text={label(children)} onPress={press}>
        {inline(children, settings)}
      </Own>
    );
  return (
    <Words style={look.a} accessibilityRole="link" onPress={press} nested>
      {inline(children, settings)}
    </Words>
  );
});
