import { safe } from 'deltadown/view';
import { type Components, toJsxRuntime } from 'hast-util-to-jsx-runtime';
import type { Token } from 'marked';
import type { ReactNode } from 'react';
import { Fragment, jsx, jsxs } from 'react/jsx-runtime';
import remarkGfm from 'remark-gfm';
import remarkParse from 'remark-parse';
import remarkRehype from 'remark-rehype';
import { type PluggableList, unified } from 'unified';

export interface PluginOptions {
  remarkPlugins?: PluggableList;
  rehypePlugins?: PluggableList;
  /** The components for the elements that come out. */
  components?: Partial<Components>;
  /**
   * Which blocks go through the plugins. All other blocks are drawn as usual, and stay fast.
   * `source` is the Markdown of the block.
   */
  test: (source: string, token: Token) => boolean;
}

/**
 * Makes a function for the `block` prop that draws some blocks with remark and rehype plugins. Such
 * a block is parsed again as a whole with every update, until the next one starts. A plugin sees
 * one block at a time.
 */
export function createPlugins(options: PluginOptions): (token: Token) => ReactNode | undefined {
  const processor = unified()
    .use(remarkParse)
    .use(remarkGfm)
    .use(options.remarkPlugins ?? [])
    .use(remarkRehype)
    .use(options.rehypePlugins ?? []);
  const drawn = new WeakMap<Token, ReactNode>();
  return (token) => {
    if (token.type === 'space' || !options.test(token.raw, token)) return;
    let node = drawn.get(token);
    if (node === undefined) {
      const tree = processor.runSync(processor.parse(token.raw));
      clean(tree, !!options.components?.img);
      node = toJsxRuntime(tree, {
        Fragment,
        jsx,
        jsxs,
        ignoreInvalidStyle: true,
        ...(options.components && { components: options.components }),
      }) as ReactNode;
      drawn.set(token, node);
    }
    return node;
  };
}

interface Node {
  type: string;
  tagName?: string;
  value?: string;
  properties?: Record<string, unknown>;
  children?: Node[];
}

/** Leaves out what `Markdown` would not draw either: other addresses, and pictures. */
function clean(node: Node, pictures: boolean): void {
  const { properties } = node;
  if (node.tagName === 'img' && !pictures) {
    node.type = 'text';
    node.value = typeof properties?.alt === 'string' ? properties.alt : '';
    return;
  }
  for (const key of ['href', 'src'])
    if (properties && key in properties && !safe.test(String(properties[key])))
      Reflect.deleteProperty(properties, key);
  for (const child of node.children ?? []) clean(child, pictures);
}
