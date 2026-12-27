import { dynamic } from '@solidjs/web';
import { createComponent, type Element } from 'solid-js';

/** What JSX for an element would be, without the compiler. */
export const element = (name: string, props: Record<string, unknown>): Element =>
  createComponent(
    dynamic(() => name, { static: true }),
    props,
  );
