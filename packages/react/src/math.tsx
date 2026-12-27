import katex, { type KatexOptions } from 'katex';
import { type ComponentType, memo, useRef } from 'react';
import type { MathProps } from './index.js';

export type { MathProps } from './index.js';

/**
 * Makes a component for `components.math` that draws formulas with KaTeX. The page also needs
 * `katex/dist/katex.min.css`.
 */
export function createFormula(options: KatexOptions = {}): ComponentType<MathProps> {
  // `trust` lets a formula load pictures and set links. The formula comes from the model.
  const settings: KatexOptions = { strict: 'ignore', trust: false, maxSize: 50, ...options };
  // biome-ignore lint/correctness/noComponentHookFactories: Called once, outside of components.
  return memo(function Formula({ text, display, done }: MathProps) {
    // Half a formula is often no formula. Until it is one again, the last one stays.
    const last = useRef<string>(undefined);
    let html: string | undefined;
    let problem: string | undefined;
    try {
      html = katex.renderToString(text, { ...settings, displayMode: display, throwOnError: true });
      last.current = html;
    } catch (error) {
      problem = error instanceof Error ? error.message : String(error);
      if (!done) html = last.current ?? '';
    }
    if (html === undefined) {
      const source = <code title={problem}>{text}</code>;
      return display ? <span data-formula="block">{source}</span> : source;
    }
    // KaTeX escapes the text of the formula.
    const inner = { dangerouslySetInnerHTML: { __html: html } };
    return <span data-formula={display ? 'block' : 'inline'} {...inner} />;
  });
}

/** Draws formulas with KaTeX and its default settings. */
export const Formula: ComponentType<MathProps> = createFormula();
