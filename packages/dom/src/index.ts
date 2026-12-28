import type { MarkdownOptions } from 'deltadown';
import {
  type CodeBlockProps,
  createView,
  type ElementView,
  type MathProps,
  type PartView,
  type Props,
  type TagProps,
  type View,
  type ViewSettings,
} from 'deltadown/view';

export { type CodeBlockProps, html, type MathProps, type TagProps } from 'deltadown/view';

/**
 * Makes the element for a part of the text. When the part changes, it is called again with the
 * element from before: change that one and return it, or return a new one.
 */
export type Component<T> = (props: T, last?: Element) => Element;

export interface Components {
  /** A whole block of code, in place of `pre` and `code`. */
  codeBlock?: Component<CodeBlockProps> | undefined;
  /** A formula. Needs `options.math`. */
  math?: Component<MathProps> | undefined;
  /**
   * Another element in place of a plain one. A function sets the attributes itself. What the
   * element contains is drawn into it.
   */
  [name: string]: string | Component<never> | undefined;
}

/** A part of the text: a word, an element, a tag, a formula or a block of code. */
export type Part = View;

/** Draws parts into an element. Called again with that element, it changes only what differs. */
export type DrawParts = (into: Element, parts: readonly Part[]) => void;

/**
 * Makes the element for any part, at any depth. For `undefined` the part is drawn as usual, and for
 * `null` not at all. `last` is the element from before, as for a component.
 */
export type DrawPart = (part: Part, draw: DrawParts, last?: Element) => Element | null | undefined;

export interface MarkdownSettings {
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
  /** The start of the ids of footnotes. Set it if one page has more than one text with footnotes. */
  id?: string | undefined;
}

export interface Markdown {
  /** Adds the next piece of the text. */
  write: (chunk: string) => void;
  /** Takes the complete text so far, in place of `write`. Pass `false` with the last one. */
  update: (text: string, streaming?: boolean) => void;
  /** The text is complete: marks that were still open are shown as they are. */
  end: () => void;
}

/** What is on the page for one view. */
interface Drawn {
  view: View;
  node: ChildNode;
  children: Drawn[];
  /** What `part` returned, if it drew this: `null` for nothing. */
  own?: Element | null;
}

/** Draws Markdown that is still arriving into an element. What did not change is not touched. */
export function createMarkdown(root: Element, settings: MarkdownSettings = {}): Markdown {
  const { options, tags = {}, pendingTags, components = {}, part, html, id } = settings;
  const stream = createView({
    options,
    tags: Object.keys(tags),
    pendingTags,
    images: !!components.img,
    html,
    id,
  });
  const page = root.ownerDocument;
  const drawn: Drawn[] = [];
  /** Views that `part` leaves as they are. */
  const usual = new WeakSet<View>();
  /** What `part` has drawn into its elements. */
  const contents = new WeakMap<Element, Drawn[]>();
  let text = '';
  // Not `replaceChildren` or `append`: the DOM that Angular has on the server lacks them.
  while (root.firstChild) root.firstChild.remove();

  /** The component of the application for a view, if there is one. */
  const find = (view: ElementView | PartView): Component<object> | undefined => {
    const name = {
      element: view.kind === 'element' ? view.name : '',
      code: 'codeBlock',
      math: 'math',
      tag: '',
    }[view.kind];
    const found = view.kind === 'tag' ? own(tags, view.props.name) : own(components, name);
    return typeof found === 'function' ? (found as Component<object>) : undefined;
  };

  const make = (view: View): Drawn => {
    if (view.kind === 'text') return { view, node: page.createTextNode(view.text), children: [] };
    const component = find(view);
    if (component) {
      const node = component(view.props);
      const children: Drawn[] = [];
      if (view.kind === 'element') draw(node, children, view.children);
      return { view, node, children };
    }
    const { name, props, children: views } = view as ElementView;
    const other = own(components, name);
    const node = page.createElement(typeof other === 'string' ? other : name);
    for (const [key, value] of Object.entries(props)) set(node, key, value);
    const children: Drawn[] = [];
    draw(node, children, views);
    return { view, node, children };
  };

  /** Changes what is there. Returns false if it has to be made again. */
  const change = (old: Drawn, view: View): boolean => {
    const last = old.view;
    if (view.kind === 'text') {
      if (last.kind !== 'text') return false;
      setText(old.node as Text, last.text, view.text);
      old.view = view;
      return true;
    }
    if (last.kind !== view.kind || nameOf(last) !== nameOf(view)) return false;
    const same = isSame(last.props, view.props);
    const component = find(view);
    let node = old.node as Element;
    if (component && !same) {
      const next = component(view.props, node);
      if (next !== node) {
        if (view.kind === 'element') while (node.firstChild) next.appendChild(node.firstChild);
        node.replaceWith(next);
        node = old.node = next;
      }
    } else if (!same) {
      const [before, now] = [last.props as Props, view.props as Props];
      for (const key of Object.keys(before)) if (!(key in now)) node.removeAttribute(key);
      for (const [key, value] of Object.entries(now))
        if (value !== before[key]) set(node, key, value);
    }
    if (view.kind === 'element') draw(node, old.children, view.children);
    old.view = view;
    return true;
  };

  /** What the application draws for a view, if anything. It is asked once for each object. */
  const ask = (view: View, old: Drawn | undefined): Drawn | undefined => {
    if (!part || usual.has(view)) return undefined;
    // Two texts in a row become a new one with every update.
    const again = old?.view.kind === 'text' && view.kind === 'text' && old.view.text === view.text;
    if (again && old.own !== undefined) return { ...old, view };
    const same = old?.own && old.view.kind === view.kind && nameOf(old.view) === nameOf(view);
    const node = part(view, drawInto, same ? (old.own ?? undefined) : undefined);
    if (node === undefined) {
      usual.add(view);
      return undefined;
    }
    // Nothing still has a place, so that the views after it keep theirs.
    if (!node) return { view, node: page.createTextNode(''), children: [], own: null };
    return { view, node, children: [], own: node };
  };

  const drawInto: DrawParts = (parent, parts) => {
    let drawn = contents.get(parent);
    if (!drawn) {
      drawn = [];
      contents.set(parent, drawn);
    }
    draw(parent, drawn, parts);
  };

  const draw = (parent: Element, drawn: Drawn[], views: readonly View[]): void => {
    let count = 0;
    const place = (view: View): void => {
      const old = drawn[count];
      if (old?.view !== view) {
        const asked = ask(view, old);
        // Parts that no component draws are drawn as their children.
        if (!asked && isPart(view) && !find(view)) {
          view.children.forEach(place);
          return;
        }
        if (asked || !old || old.own !== undefined || !change(old, view)) {
          const made = asked ?? make(view);
          if (!old) parent.appendChild(made.node);
          else if (old.node !== made.node) old.node.replaceWith(made.node);
          drawn[count] = made;
        }
      }
      count++;
    };
    views.forEach(place);
    for (const { node } of drawn.splice(count)) node.remove();
  };

  const update = (next: string, streaming = true) => {
    text = next;
    draw(root, drawn, stream.update(text, streaming));
  };
  return {
    update,
    write: (chunk) => {
      update(text + chunk);
    },
    end: () => {
      update(text, false);
    },
  };
}

/** Only the end changes, so a selection stays and the browser has less to do. */
function setText(node: Text, last: string, text: string): void {
  // `startsWith` reads long texts one character at a time in V8. Equal slices are compared at once.
  const starts = (length: number) => text.slice(0, length) === last.slice(0, length);
  const all = last.length;
  // Code ends with a line break, and the next piece comes before it.
  const kept = last.endsWith('\n') && !starts(all) ? all - 1 : all;
  if (starts(kept)) node.replaceData(kept, all - kept, text.slice(kept));
  else node.data = text;
}

const isPart = (view: View): view is PartView => view.kind !== 'text' && view.kind !== 'element';

const nameOf = (view: View): string =>
  view.kind === 'element' ? view.name : view.kind === 'tag' ? view.props.name : '';

const own = <T>(object: Record<string, T>, key: string): T | undefined =>
  Object.hasOwn(object, key) ? object[key] : undefined;

const set = (node: Element, name: string, value: string | number | true) => {
  node.setAttribute(name, value === true ? '' : String(value));
};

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
