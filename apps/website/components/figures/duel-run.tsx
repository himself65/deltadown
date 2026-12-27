import '@deltadown/react/styles.css';
import { flushSync } from 'react-dom';
import { createRoot } from 'react-dom/client';
import texts from '@/data/texts.json';
import { must } from '@/lib/must';
import type { Library, TextName } from '@/lib/results';
import { draw, load } from './race-run';

const step = 24;
/** How long the first library is slowed down to, in milliseconds. */
const slow = 4500;
/** The share of a frame for the one that is still drawing after that, in milliseconds. */
const full = 9;

export interface Progress {
  /** Milliseconds the library has worked. */
  ms: number;
  /** From 0 to 1. */
  part: number;
}

const frame = () => new Promise<number>((done) => requestAnimationFrame(done));

/**
 * Draws one text with two libraries, side by side. Both get the same time to work: whatever the
 * first one spends on an update, the other one may spend too. Resolves when both are done.
 */
export async function duel(
  libraries: [Library, Library],
  name: TextName,
  boxes: [HTMLElement, HTMLElement],
  signal: AbortSignal,
  show: (side: 0 | 1, progress: Progress) => void,
) {
  const text = texts[name];
  const messages = await Promise.all(libraries.map((library) => must(load[library])()));
  // Code that has run before is faster. Give both the same time to warm up.
  for (const Message of messages)
    for (let ms = 0, rounds = 0; ms < 120 && rounds < 10; rounds++) {
      let once = 0;
      for await (const spent of draw(Message, texts.answer, step)) {
        signal.throwIfAborted();
        once = spent;
      }
      ms += once;
    }
  signal.throwIfAborted();

  const sides = ([0, 1] as const).map((side) => {
    const box = boxes[side];
    const Message = must(messages[side]);
    const root = createRoot(box);
    return { side, box, root, Message, end: 0, spent: 0 };
  });
  type Side = (typeof sides)[number];
  const done = ({ end }: Side) => end >= text.length;
  const update = (it: Side) => {
    it.end = Math.min(it.end + step, text.length);
    const start = performance.now();
    // oxlint-disable-next-line @eslint-react/dom-no-flush-sync -- The time of each update is measured.
    flushSync(() => { it.root.render(<it.Message>{text.slice(0, it.end)}</it.Message>); });
    it.spent += performance.now() - start;
  };
  const [first, second] = [must(sides[0]), must(sides[1])];
  signal.addEventListener('abort', () => { for (const { root } of sides) setTimeout(() => { root.unmount(); }); }, { once: true });

  let before = await frame();
  let due = 0;
  while (!done(first) || !done(second)) {
    const now = await frame();
    signal.throwIfAborted();
    if (!done(first) && !done(second)) {
      due += (Math.min(now - before, 50) / slow) * (text.length / step);
      for (; due >= 1 && !done(first); due--) update(first);
      while (second.spent < first.spent && !done(second)) update(second);
    } else {
      const rest = done(first) ? second : first;
      const limit = rest.spent + full;
      while (rest.spent < limit && !done(rest)) update(rest);
    }
    before = now;
    for (const { side, box, spent, end } of sides) {
      box.scrollTop = box.scrollHeight;
      show(side, { ms: spent, part: end / text.length });
    }
  }
}
