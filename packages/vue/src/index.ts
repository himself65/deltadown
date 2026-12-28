import type { MarkdownOptions } from 'deltadown';
import { createView, type PartView, type View, type ViewSettings } from 'deltadown/view';
import {
  type Component,
  computed,
  createVNode,
  defineComponent,
  Fragment,
  h,
  type PropType,
  Text,
  useId,
  type VNode,
  type VNodeChild,
} from 'vue';

export { type CodeBlockProps, html, type MathProps, type TagProps } from 'deltadown/view';

export interface Components {
  /** A whole block of code, in place of `pre` and `code`. Gets `CodeBlockProps`. */
  codeBlock?: Component | undefined;
  /** A formula. Needs `options.math`. Gets `MathProps`. */
  math?: Component | undefined;
  /**
   * Another element in place of a plain one. A component gets the attributes by their names in
   * HTML, and what the element contains in its default slot.
   */
  [name: string]: string | Component | undefined;
}

/** A part of the text: a word, an element, a tag, a formula or a block of code. */
export type Part = View;

/**
 * Draws any part, at any depth. For `undefined` the part is drawn as usual, and for `null` not at
 * all. `draw` is for the children of the part.
 */
export type DrawPart = (
  part: Part,
  draw: (parts: readonly Part[]) => VNode[],
) => VNodeChild | undefined;

/** What the application draws itself. The same object until an entry changes. */
interface Own {
  tags: Record<string, Component>;
  components: Components;
  part: DrawPart | undefined;
}

/** Draws Markdown that is still arriving. What did not change is not drawn again. */
export const Markdown = defineComponent({
  name: 'DeltadownMarkdown',
  props: {
    /** The complete text so far. */
    text: { type: String, required: true },
    /** Pass `false` with the last text: marks that are still open are then shown as they are. */
    streaming: { type: Boolean, default: true },
    /** The grammar, as for `createIncrementalLexer`. A name in `tags` needs no rule of its own. */
    options: Object as PropType<MarkdownOptions>,
    /** Components for your own tags, by name. They get `TagProps`. */
    tags: Object as PropType<Record<string, Component>>,
    /**
     * Draws the component of a tag from the end of its name on, with `pending` and the attributes
     * that are complete. Without it, nothing is drawn until the opening tag is complete.
     */
    pendingTags: Boolean,
    /** Your elements in place of the plain ones. Pictures are text until there is an `img`. */
    components: Object as PropType<Components>,
    /** Draws any part your way. It comes before `tags` and `components`. */
    part: Function as PropType<DrawPart>,
    /** Draws HTML: pass `html`. Without it, HTML is text. */
    html: Function as PropType<NonNullable<ViewSettings['html']>>,
    /** The start of the ids of footnotes. By default it comes from `useId`. */
    id: String,
  },
  setup(props) {
    const id = `${useId()}-`;
    // People write these objects in the template, so every render brings new ones. They are
    // compared by what is in them.
    const own = computed((last?: Own): Own => {
      const { part } = props;
      const now = { tags: { ...props.tags }, components: { ...props.components }, part };
      return last &&
        last.part === part &&
        isSame(last.tags, now.tags) &&
        isSame(last.components, now.components)
        ? last
        : now;
    });
    const key = computed(() => JSON.stringify([props.options ?? {}, Object.keys(own.value.tags)]));
    const images = computed(() => !!get(own.value.components, 'img'));
    const view = computed(() => {
      const [options, tags] = JSON.parse(key.value) as [MarkdownOptions, string[]];
      const { html, pendingTags } = props;
      const settings = { options, tags, pendingTags, images: images.value, html };
      return createView({ ...settings, id: props.id ?? id });
    });
    const views = computed(() => view.value.update(props.text, props.streaming));
    return () => draw(views.value, own.value);
  },
});

/** One view. Vue skips it while `view` and `own` are the same objects. */
const One: Component = defineComponent({
  name: 'DeltadownPart',
  props: {
    view: { type: Object as PropType<View>, required: true },
    own: { type: Object as PropType<Own>, required: true },
  },
  setup: (props) => () => {
    const { view, own } = props;
    const node = own.part?.(view, (parts) => draw(parts, own));
    // The server puts words next to each other in one text, so words of yours get marks around them.
    if (typeof node === 'string' || typeof node === 'number') return h(Fragment, [node]);
    if (node !== undefined) return node;
    if (view.kind === 'text') return view.text;
    if (view.kind !== 'element') {
      const component = find(view, own);
      return component ? h(component, view.props) : draw(view.children, own);
    }
    const { name, children } = view;
    const other = get(own.components, name) ?? name;
    return typeof other === 'string'
      ? h(other, view.props, draw(children, own))
      : h(other, view.props, children.length ? { default: () => draw(children, own) } : undefined);
  },
});

/** Parts that no component draws are drawn as their children. */
const draw = (views: readonly View[], own: Own): VNode[] =>
  views
    .flatMap((view) => (!own.part && isPart(view) && !find(view, own) ? view.children : view))
    .map((view, key) =>
      view.kind === 'text' && !own.part
        ? createVNode(Text, { key }, view.text)
        : h(One, { key, view, own }),
    );

const isPart = (view: View): view is PartView => view.kind !== 'text' && view.kind !== 'element';

/** The component of the application for a part, if there is one. */
const find = (view: PartView, { tags, components }: Own): Component | undefined => {
  if (view.kind === 'tag') return get(tags, view.props.name);
  const found = get(components, view.kind === 'code' ? 'codeBlock' : 'math');
  return typeof found === 'string' ? undefined : found;
};

/** The text can name a tag `constructor`, so only what the object has itself counts. */
const get = <T>(object: Record<string, T>, key: string): T | undefined =>
  Object.hasOwn(object, key) ? object[key] : undefined;

const isSame = (a: Record<string, unknown>, b: Record<string, unknown>): boolean => {
  const keys = Object.keys(b);
  return keys.length === Object.keys(a).length && keys.every((key) => get(a, key) === b[key]);
};
