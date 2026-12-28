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
  type ComponentType,
  createContext,
  memo,
  type ReactNode,
  use,
  useEffect,
  useMemo,
  useRef,
} from 'react';
import {
  Linking,
  ScrollView,
  type StyleProp,
  Text,
  type TextStyle,
  useColorScheme,
  View,
} from 'react-native';
import { type Look, look, type MarkdownStyles } from './styles.js';

export { html } from 'deltadown/view';
export type { CodeBlockProps, MarkdownOptions, MarkdownStyles, MathProps, TagProps };

/** What a component for pictures gets. The address is checked. */
export interface ImageProps {
  src: string;
  alt: string;
  title: string | undefined;
}

/** Your components in place of the ones that are there. */
export interface Components {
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
  components?: Components | undefined;
  /** Added to the styles that are there. Compared by value. */
  styles?: MarkdownStyles | undefined;
  /** The colors. By default those of the system. */
  colorScheme?: 'light' | 'dark' | undefined;
  /** Opens a link. By default the system does, and links without a protocol do nothing. */
  onLinkPress?: ((href: string) => void) | undefined;
  /** Lets readers select text. */
  selectable?: boolean | undefined;
  /** Pass `html` from this package to draw the HTML in the text. Without it, HTML is text. */
  html?: ViewSettings['html'];
}

interface Settings {
  look: Look;
  tags: Record<string, ComponentType<TagProps>> | undefined;
  components: Components | undefined;
  selectable: boolean;
  /** Links without a protocol can be opened too. */
  opensAll: boolean;
  open: (href: string) => void;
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
    return createView({ options, tags, images, html });
  }, [grammar, images, html]);
  const parts = useMemo(() => view.update(children, streaming), [view, children, streaming]);

  const openRef = useRef(onLinkPress);
  useEffect(() => {
    openRef.current = onLinkPress;
  });
  const opensAll = Boolean(onLinkPress);
  const settings = useMemo<Settings>(() => {
    const styles = look(dark) as unknown as Record<string, object>;
    for (const [name, style] of Object.entries(JSON.parse(own) as Record<string, object>))
      styles[name] = { ...styles[name], ...style };
    const open = (href: string) => {
      if (openRef.current) openRef.current(href);
      // There may be no app for the address, such as a phone number on a tablet.
      else Linking.openURL(href).catch(() => undefined);
    };
    return { look: styles as unknown as Look, tags, components, selectable, opensAll, open };
  }, [dark, own, tags, components, selectable, opensAll]);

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
  const before = Object.entries(lastRef.current ?? {});
  const now = new Map<string, unknown>(Object.entries(next ?? {}));
  if (before.length !== now.size || before.some(([key, value]) => now.get(key) !== value))
    lastRef.current = next;
  return lastRef.current;
}
/* oxlint-enable react/refs */

const blocks = new Set(
  (
    'blockquote caption dd details div dl dt figcaption figure h1 h2 h3 h4 h5 h6 hr li ol p pre ' +
    'section summary table ul'
  ).split(' '),
);

/** Whether a part can stand in a line. Native text can only have text and small views inside. */
function inLine(part: Part): boolean {
  if (part.kind === 'text' || part.kind === 'tag') return true;
  if (part.kind === 'code') return false;
  if (part.kind === 'math') return !part.props.display;
  return !blocks.has(part.name) && part.children.every(inLine);
}

const blank = (part: Part) => part.kind === 'text' && !part.text.trim();

/** Blocks one below the other. Parts between them that can stand in a line share one. */
function Blocks({ parts }: { parts: readonly Part[] }): ReactNode {
  const groups: (Part | Part[])[] = [];
  for (const part of parts) {
    const last = groups.at(-1);
    if (!inLine(part)) groups.push(part);
    else if (Array.isArray(last)) last.push(part);
    else groups.push([part]);
  }
  return groups.map((group, i) =>
    Array.isArray(group) ? <Line key={i} parts={group} /> : <Block key={i} part={group} />,
  );
}

interface LineProps {
  parts: readonly Part[];
  style?: StyleProp<TextStyle>;
  heading?: boolean;
}

/** A paragraph, or other text that wraps. */
function Line({ parts, style, heading = false }: LineProps): ReactNode {
  const { look, selectable, tags, components } = useSettings();
  const shown = parts.filter((part) => !blank(part));
  const [only] = shown;
  if (!only) return null;
  // A card can be as wide as the answer only outside of text.
  const alone =
    only.kind === 'tag'
      ? tags?.[only.props.name]
      : only.kind === 'element' && only.name === 'img' && components?.img;
  if (alone && shown.length === 1) return <Inside part={only} />;
  return (
    <Text
      style={[look.text, style]}
      selectable={selectable}
      {...(heading && { accessibilityRole: 'header' })}
    >
      <Inline parts={parts} />
    </Text>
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
          <Blocks parts={children} />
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

const plain = (parts: readonly Part[]): string =>
  parts.map((part) => (part.kind === 'text' ? part.text : plain(part.children))).join('');

/** Code keeps its lines, so it scrolls to the side. */
function Pre({ children }: { children: string }): ReactNode {
  const { look, selectable } = useSettings();
  return (
    <View style={look.pre}>
      <ScrollView horizontal>
        <Text style={[look.text, look.preText]} selectable={selectable}>
          {children}
        </Text>
      </ScrollView>
    </View>
  );
}

function List({ list }: { list: ElementView }): ReactNode {
  const { look } = useSettings();
  const start = Number(list.props.start ?? 1);
  const items = list.children.filter((part) => !blank(part));
  return (
    <View style={look.list}>
      {items.map((item, i) => (
        <Item key={i} item={item} marker={list.name === 'ol' ? `${String(start + i)}.` : '•'} />
      ))}
    </View>
  );
}

const Item = memo(function Item({ item, marker }: { item: Part; marker: string }): ReactNode {
  const { look } = useSettings();
  const parts = item.kind === 'text' ? [item] : item.children;
  const task = readTask(parts);
  return (
    <View style={look.item}>
      {task ? (
        <View
          style={look.checkbox}
          accessible
          accessibilityRole="checkbox"
          accessibilityState={{ checked: task.checked, disabled: true }}
        >
          {task.checked && <Text style={[look.text, tick]}>✓</Text>}
        </View>
      ) : (
        <Text style={[look.text, look.marker]}>{marker}</Text>
      )}
      <View style={look.itemContent}>
        <Blocks parts={task?.parts ?? parts} />
      </View>
    </View>
  );
});

const tick: TextStyle = { fontSize: 11, lineHeight: 13, fontWeight: '700' };

/** The checkbox of a task is its first part, or the first one of its first paragraph. */
function readTask(parts: readonly Part[]): { checked: boolean; parts: Part[] } | undefined {
  const [first, ...rest] = parts;
  if (first?.kind !== 'element') return undefined;
  if (first.name === 'input') {
    const [next, ...others] = rest;
    const text = next?.kind === 'text' ? { ...next, text: next.text.trimStart() } : next;
    return { checked: first.props.checked === true, parts: text ? [text, ...others] : [] };
  }
  const inside = first.name === 'p' && readTask(first.children);
  return inside
    ? { checked: inside.checked, parts: [{ ...first, children: inside.parts }, ...rest] }
    : undefined;
}

const isElement = (part: Part): part is ElementView => part.kind === 'element';

/** Wide tables scroll to the side. All columns have the same width, so new rows move nothing. */
function Table({ table }: { table: ElementView }): ReactNode {
  const { look } = useSettings();
  const sections = table.children.filter(isElement);
  const caption = sections.find(({ name }) => name === 'caption');
  const rows = sections.flatMap(({ children }) =>
    children.filter(isElement).filter(({ name }) => name === 'tr'),
  );
  return (
    <>
      {caption && <Blocks parts={caption.children} />}
      <ScrollView horizontal contentContainerStyle={grow}>
        <View style={look.table}>
          {rows.map((row, i) => (
            <Row key={i} row={row} />
          ))}
        </View>
      </ScrollView>
    </>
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
  const { name, props, children } = cell;
  const span = Number(props.colspan ?? 1);
  const { width } = look.td;
  const wide = span > 1 && {
    flexGrow: span,
    width: typeof width === 'number' ? width * span : width,
  };
  const textAlign = /^text-align:(left|right|center|justify)$/.exec(String(props.style))?.[1] as
    | TextStyle['textAlign']
    | undefined;
  return (
    <View style={[look.td, wide]}>
      {children.every(inLine) ? (
        <Line parts={children} style={[name === 'th' && look.th, textAlign && { textAlign }]} />
      ) : (
        <Blocks parts={children} />
      )}
    </View>
  );
});

/** Parts of a line. A line break in the source is a space, as in HTML. */
function Inline({ parts }: { parts: readonly Part[] }): ReactNode {
  return parts.map((part, i) =>
    part.kind === 'text' ? (
      part.text.replace(/[ \t]*\n[ \t]*/g, ' ')
    ) : (
      <Inside key={i} part={part} />
    ),
  );
}

const digits = '⁰¹²³⁴⁵⁶⁷⁸⁹';

const Inside = memo(function Inside({ part }: { part: Part }): ReactNode {
  const { look, tags, components, opensAll, open } = useSettings();
  if (part.kind === 'text') return part.text;
  if (part.kind === 'tag') {
    const Tag = tags?.[part.props.name];
    return Tag ? <Tag {...part.props} /> : <Inline parts={part.children} />;
  }
  if (part.kind === 'math') {
    const Formula = components?.math;
    return Formula ? <Formula {...part.props} /> : <Inline parts={part.children} />;
  }
  const { children } = part;
  if (part.kind === 'code') return <Inline parts={children} />;

  const { name, props } = part;
  const styled = (style: TextStyle) => (
    <Text style={style}>
      <Inline parts={children} />
    </Text>
  );
  switch (name) {
    case 'br':
      return '\n';
    case 'input':
      return props.checked ? '☑' : '☐';
    case 'img': {
      const { src, alt = '', title } = props;
      const Picture = components?.img;
      if (!Picture) return String(alt);
      return (
        <Picture src={String(src)} alt={String(alt)} title={title ? String(title) : undefined} />
      );
    }
    case 'a': {
      const href = String(props.href);
      if (!opensAll && !/^[a-z][a-z\d+.-]*:/i.test(href)) return <Inline parts={children} />;
      return (
        <Text
          style={look.a}
          accessibilityRole="link"
          onPress={() => {
            open(href);
          }}
        >
          <Inline parts={children} />
        </Text>
      );
    }
    case 'sup': {
      // Native text cannot raise a part of a line. The number of a note has digits for that. It
      // is no link: there is no page to jump in.
      const text = plain(children);
      if (!/^\d+$/.test(text)) return styled({ fontSize: 12 });
      return text.replace(/\d/g, (digit) => digits.charAt(Number(digit)));
    }
    case 'strong':
    case 'b':
      return styled(look.strong);
    case 'em':
    case 'i':
    case 'cite':
    case 'dfn':
    case 'var':
      return styled(look.em);
    case 'del':
    case 's':
      return styled(look.del);
    case 'code':
    case 'kbd':
    case 'samp':
      return styled(look.code);
    case 'u':
    case 'ins':
      return styled({ textDecorationLine: 'underline' });
    case 'sub':
    case 'small':
      return styled({ fontSize: 12 });
    default:
      return <Inline parts={children} />;
  }
});
