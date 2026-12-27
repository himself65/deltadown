import { must } from '@/lib/must';
import type { ComponentType } from 'react';
import { flushSync } from 'react-dom';
import { createRoot } from 'react-dom/client';
import texts from '@/data/texts.json';
import type { Library, TextName } from '@/lib/results';

export type Message = ComponentType<{ children: string }>;

/** Each library as in bench/website. */
export const load: Partial<Record<Library, () => Promise<Message>>> = {
  'deltadown-styled': async () => {
    const [{ StyledMarkdown }, { html }] = await Promise.all([import('@deltadown/react/ui'), import('@deltadown/react/html')]);
    const options = { footnotes: true };
    return ({ children }) => <StyledMarkdown streaming images html={html} options={options}>{children}</StyledMarkdown>;
  },
  streamdown: async () => (await import('streamdown')).Streamdown,
  'react-markdown': async () => {
    const [{ default: Markdown }, { default: gfm }] = await Promise.all([import('react-markdown'), import('remark-gfm')]);
    const plugins = [gfm];
    return ({ children }) => <Markdown remarkPlugins={plugins}>{children}</Markdown>;
  },
  'markdown-to-jsx': async () => {
    const { default: Markdown } = await import('markdown-to-jsx/react');
    const options = { optimizeForStreaming: true };
    return ({ children }) => <Markdown options={options}>{children}</Markdown>;
  },
};

const task = () => new Promise((done) => setTimeout(done));

/** Draws one text from its first characters to the last. Yields the milliseconds spent so far. */
export async function* draw(Message: Message, text: string, step: number) {
  const box = document.createElement('div');
  box.hidden = true;
  document.body.append(box);
  const root = createRoot(box);
  try {
    let spent = 0;
    for (let end = step; end < text.length + step; ) {
      const start = performance.now();
      let now = start;
      // Some updates at a time, because the clock of a normal page is coarse.
      for (; end < text.length + step && now - start < 10; end += step) {
        // oxlint-disable-next-line @eslint-react/dom-no-flush-sync -- The time of each update is measured.
        flushSync(() => { root.render(<Message>{text.slice(0, end)}</Message>); });
        now = performance.now();
      }
      yield (spent += now - start);
      await task();
    }
  } finally {
    root.unmount();
    box.remove();
  }
}

/**
 * The milliseconds that each library needs for all updates of a text, on this device. `show` gets
 * the time so far. Stops with the signal.
 */
export async function run(
  libraries: Library[],
  text: TextName,
  step: number,
  signal: AbortSignal,
  show: (library: number, ms: number) => void,
) {
  const messages = await Promise.all(libraries.map((library) => must(load[library])()));
  for (const [i, Message] of messages.entries()) {
    const once = async (name: TextName, seen?: (ms: number) => void) => {
      let last = 0;
      for await (const ms of draw(Message, texts[name], step)) {
        signal.throwIfAborted();
        seen?.(ms);
        last = ms;
      }
      return last;
    };
    // Code that has run before is faster. Give each library the same time to warm up.
    for (let ms = 0, rounds = 0; ms < 200 && rounds < 20; rounds++) ms += await once('answer');
    // A short time needs more than one round.
    let sum = 0;
    let rounds = 0;
    do {
      sum += await once(text, rounds ? undefined : (ms) => { show(i, ms); });
      rounds++;
    } while (sum < 60);
    show(i, sum / rounds);
  }
}
