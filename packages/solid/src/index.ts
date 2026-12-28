import { dynamic } from '@solidjs/web';
import type { MarkdownOptions } from 'deltadown';
import {
  type CodeBlockProps,
  createView,
  type MathProps,
  type TagProps,
  type View,
  type ViewSettings,
} from 'deltadown/view';
import {
  type Accessor,
  type Component,
  createComponent,
  createMemo,
  createUniqueId,
  type Element,
  mapArray,
  merge,
  untrack,
} from 'solid-js';

export { type CodeBlockProps, html, type MathProps, type TagProps } from 'deltadown/view';

export interface Components {
  /** A whole block of code, in place of `pre` and `code`. */
  codeBlock?: Component<CodeBlockProps> | undefined;
  /** A formula. Needs `options.math`. */
  math?: Component<MathProps> | undefined;
  /** Another element in place of a plain one. It gets the attributes and `children`. */
  [name: string]: string | Component<never> | undefined;
}

/** A part of the text: a word, an element, a tag, a formula or a block of code. */
export type Part = View;

/** What a component from `part` gets. */
export interface PartProps {
  part: Part;
  /** Draws parts as usual: `<props.draw parts={props.part.children} />`. */
  draw: Component<{ parts: readonly Part[] }>;
}

/**
 * Finds the component for any part, at any depth. For `undefined` the part is drawn as usual, and
 * for `null` not at all. The component stays while the function returns the same one.
 */
export type DrawPart = (part: Part) => Component<PartProps> | null | undefined;

export interface MarkdownProps {
  /** The complete text so far. */
  text: string;
  /** More text can arrive. True by default. Pass `false` with the last text. */
  streaming?: boolean | undefined;
  /** The grammar, as for `createIncrementalLexer`. A name in `tags` needs no rule of its own. */
  options?: MarkdownOptions | undefined;
  /** Components for your own tags, by name. */
  tags?: Record<string, Component<TagProps>> | undefined;
  /**
   * Draws the component of a tag from the end of its name on, with `pending` and the attributes
   * that are complete. Without it, nothing is drawn until the opening tag is complete.
   */
  pendingTags?: boolean | undefined;
  /** Your elements in place of the plain ones. Pictures are text until there is an `img`. */
  components?: Components | undefined;
  /** Draws any part your way. It comes before `tags` and `components`. */
  part?: DrawPart | undefined;
  /** Draws HTML: pass `html`. Without it, HTML is text. */
  html?: ViewSettings['html'];
  /** The start of the ids of footnotes. By default an id that Solid makes. */
  id?: string | undefined;
}

/** What draws a view: a component, the name of an element, or nothing but its content. */
type Target = Component<never> | string | undefined;
interface Find {
  (view: Exclude<View, { kind: 'text' }>): Target;
  own: (view: View) => ReturnType<DrawPart>;
  draw: PartProps['draw'];
}

/** Draws Markdown that is still arriving. What did not change does not run again. */
export function Markdown(props: MarkdownProps): Element {
  const unique = createUniqueId();
  // An object that is written in place is a new one with every read, so each is read once.
  const tags = createMemo(() => props.tags ?? {});
  const components = createMemo(() => props.components ?? {});

  // Options are small and often written in place, so they are compared by value.
  const key = createMemo(() => {
    const images = !!own(components(), 'img');
    const id = props.id ?? unique;
    const { options, pendingTags } = props;
    return JSON.stringify({ options, tags: Object.keys(tags()), pendingTags, images, id });
  });
  const stream = createMemo(() =>
    createView({ ...(JSON.parse(key()) as ViewSettings), html: props.html }),
  );
  const views = createMemo(() => stream().update(props.text, props.streaming ?? true));

  const part = createMemo(() => ({ find: props.part }));

  const find: Find = Object.assign(
    (view: Exclude<View, { kind: 'text' }>): Target => {
      if (view.kind === 'tag') return own(tags(), view.props.name);
      if (view.kind === 'element') return own(components(), view.name) ?? view.name;
      return own(components(), view.kind === 'code' ? 'codeBlock' : 'math');
    },
    {
      own: (view: View) => part().find?.(view),
      draw: (props: { parts: readonly Part[] }) => list(() => props.parts, find),
    },
  );
  return list(views, find);
}

/** Views go by position: the last one is another object after every write, in the same element. */
const list = (views: Accessor<readonly View[]>, find: Find): Element =>
  shown(mapArray(views, (view: Accessor<View>) => draw(view, find), { keyed: false }));

/** Solid calls a function where it draws. Its types only know what its compiler writes. */
const shown = (content: Accessor<Element>) => content as unknown as Element;

/** Draws what is at one position. Only another kind or target makes it again. */
function draw(view: Accessor<View>, find: Find): Element {
  const what = createMemo(
    () => {
      const now = view();
      const own = find.own(now);
      const target = own !== undefined || now.kind === 'text' ? undefined : find(now);
      return { kind: now.kind, own, target };
    },
    { equals: (a, b) => a.kind === b.kind && a.own === b.own && a.target === b.target },
  );
  const children = () => {
    const now = view();
    return now.kind === 'text' ? [] : now.children;
  };
  const drawn = createMemo((): Element => {
    const { kind, own, target } = what();
    if (own === null) return null;
    if (own)
      return untrack(() =>
        createComponent(own, {
          get part() {
            return view();
          },
          draw: find.draw,
        }),
      );
    if (kind === 'text') return textOf(view());
    if (!target) return list(children, find);
    return untrack(() => make(target, view, () => list(children, find)));
  });
  return shown(drawn);
}

function make(target: Component<never> | string, view: Accessor<View>, inside: () => Element) {
  const props = createMemo(
    (): object => {
      const now = view();
      if (now.kind === 'text') return {};
      if (typeof target !== 'string' || !('checked' in now.props)) return now.props;
      // For Solid, `checked` is the property. This is the attribute.
      const { checked, ...rest } = now.props;
      return { ...rest, defaultChecked: checked };
    },
    { equals: isSame },
  );
  const all =
    untrack(view).kind === 'element'
      ? merge(props, {
          get children() {
            return inside();
          },
        })
      : merge(props);
  const component = typeof target === 'string' ? dynamic(() => target, { static: true }) : target;
  return createComponent(component as Component<object>, all);
}

const textOf = (view: View): string => (view.kind === 'text' ? view.text : '');

const own = <T>(object: Record<string, T>, key: string): T | undefined =>
  Object.hasOwn(object, key) ? object[key] : undefined;

/** The values are plain, or in `attributes` of a tag one level down. */
function isSame(a: object, b: object): boolean {
  if (a === b) return true;
  const [before, now] = [new Map<string, unknown>(Object.entries(a)), Object.entries(b)];
  return (
    before.size === now.length &&
    now.every(([key, value]: [string, unknown]) => {
      const last = before.get(key);
      return typeof value === 'object' && value && typeof last === 'object' && last
        ? isSame(last, value)
        : last === value;
    })
  );
}
