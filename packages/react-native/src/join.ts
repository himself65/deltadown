import type { View as Part } from 'deltadown/view';
import { blank, group, inLine, plain, readItem, readList } from './parts.js';

/** A line of a text that several blocks share. */
export interface JoinedLine {
  parts: readonly Part[];
  /** The name of a heading. */
  heading: 'h1' | 'h2' | 'h3' | 'h4' | 'h5' | 'h6' | undefined;
  marker: string | undefined;
  /** How many lists are around it. */
  depth: number;
  /** The line before it is in the same list. */
  close: boolean;
}

export interface Joined {
  lines: JoinedLine[];
  length: number;
}

/**
 * A text is laid out again as a whole when something is added to it, so a long answer gets a new
 * one after this many characters. A selection ends there.
 */
export const joinLimit = 10_000;

const heading = /^h[1-6]$/;

/** The lines of a part that is only text, or `null`. `own` is for parts that the application draws. */
export function createJoin(own: (part: Part) => boolean, alone: (part: Part) => boolean) {
  const known = new WeakMap<Part, Joined | null>();

  const read = (parts: readonly Part[], depth: number, marker?: string): JoinedLine[] | null => {
    const lines: JoinedLine[] = [];
    const add = (parts: readonly Part[], heading?: string): boolean => {
      const shown = parts.filter((part) => !blank(part));
      if (shown.length === 1 && shown[0] && alone(shown[0])) return false;
      if (shown.length)
        lines.push({
          parts,
          heading: heading as JoinedLine['heading'],
          marker: lines.length ? undefined : marker,
          depth,
          close: depth > 0,
        });
      return true;
    };
    for (const one of group(parts)) {
      if (Array.isArray(one)) {
        if (!add(one)) return null;
      } else if (one.kind !== 'element' || own(one)) {
        return null;
      } else if (one.name === 'p' || heading.test(one.name)) {
        if (!one.children.every(inLine)) return null;
        if (!add(one.children, one.name === 'p' ? undefined : one.name)) return null;
      } else if (one.name === 'ul' || one.name === 'ol') {
        // An item can begin with another list. Its marker has a line of its own then.
        if (marker !== undefined && !lines.length) lines.push(empty(marker, depth));
        for (const { item, marker } of readList(one)) {
          if (own(item)) return null;
          const { checked, parts } = readItem(item);
          const sign = checked === undefined ? marker : checked ? '☑' : '☐';
          const inside = read(parts, depth + 1, sign);
          if (!inside) return null;
          lines.push(...(inside.length ? inside : [empty(sign, depth + 1)]));
        }
      } else {
        return null;
      }
    }
    return lines;
  };

  return (part: Part | Part[]): Joined | null => {
    // Parts between blocks are a new list each time, and rare.
    const cached = Array.isArray(part) ? undefined : known.get(part);
    if (cached !== undefined) return cached;
    const lines = read(Array.isArray(part) ? part : [part], 0);
    const [first] = lines ?? [];
    // The space before a list is that of a block.
    if (lines && first) lines[0] = { ...first, close: false };
    const length = (lines ?? []).reduce((sum, { parts }) => sum + plain(parts).length + 2, 0);
    const joined = lines && { lines, length };
    if (!Array.isArray(part)) known.set(part, joined);
    return joined;
  };
}

const empty = (marker: string, depth: number): JoinedLine => ({
  parts: [],
  heading: undefined,
  marker,
  depth,
  close: depth > 0,
});
