import { render } from 'svelte/server';
import { Markdown } from '../src/index.js';
import { samples } from './samples.js';

/** The HTML from the server for every sample. */
export const pages = Object.fromEntries(
  Object.entries(samples).map(([name, props]) => [name, render(Markdown, { props }).body]),
);
