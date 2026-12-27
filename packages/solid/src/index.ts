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

export interface MarkdownProps {
  /** The complete text so far. */
  text: string;
  /** More text can arrive. True by default. Pass `false` with the last text. */
  streaming?: boolean | undefined;
  /** The grammar, as for `createIncrementalLexer`. A name in `tags` needs no rule of its own. */
  options?: MarkdownOptions | undefined;
  /** Components for your own tags, by name. */
  tags?: Record<string, Component<TagProps>> | undefined;
  /** Your elements in place of the plain ones. Pictures are text until there is an `img`. */
  components?: Components | undefined;
  /** Draws HTML: pass `html`. Without it, HTML is text. */
  html?: ViewSettings['html'];
  /** The start of the ids of footnotes. By default an id that Solid makes. */
  id?: string | undefined;
}

/** What draws a view: a component, the name of an element, or nothing but its content. */
type Target = Component<never> | string | undefined;
type Find = (view: Exclude<View, { kind: 'text' }>) => Target;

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
    return JSON.stringify({ options: props.options, tags: Object.keys(tags()), images, id });
  });
  const stream = createMemo(() =>
    createView({ ...(JSON.parse(key()) as ViewSettings), html: props.html }),
  );
  const views = createMemo(() => stream().update(props.text, props.streaming ?? true));

  const find: Find = (view) => {
    if (view.kind === 'tag') return own(tags(), view.props.name);
    if (view.kind === 'element') return own(components(), view.name) ?? view.name;
    return own(components(), view.kind === 'code' ? 'codeBlock' : 'math');
  };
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
      return { kind: now.kind, target: now.kind === 'text' ? undefined : find(now) };
    },
    { equals: (a, b) => a.kind === b.kind && a.target === b.target },
  );
  const children = () => {
    const now = view();
    return now.kind === 'text' ? [] : now.children;
  };
  const drawn = createMemo((): Element => {
    const { kind, target } = what();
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
