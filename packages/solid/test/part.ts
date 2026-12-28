import { type Component, createComponent } from 'solid-js';
import type { DrawPart, PartProps } from '../src/index.ts';
import { element } from './element.ts';

const Box: Component<PartProps> = (props) =>
  element('aside', {
    get children() {
      return createComponent(props.draw, {
        get parts() {
          return props.part.kind === 'text' ? [] : props.part.children;
        },
      });
    },
  });

/** Draws a quote as a box, and leaves out what is deleted. */
export const part: DrawPart = (part) => {
  if (part.kind !== 'element') return undefined;
  if (part.name === 'del') return null;
  return part.name === 'blockquote' ? Box : undefined;
};
