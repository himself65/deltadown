import { execFileSync } from 'node:child_process';
import { join } from 'node:path';
import { hydrate } from '@solidjs/web';
import { createComponent, createSignal, flush } from 'solid-js';
import { afterEach, expect, test, vi } from 'vitest';
import { normal } from '../../deltadown/test/html.js';
import { page } from '../../deltadown/test/samples.js';
import { Markdown } from '../src/index.js';
import { part } from './part.js';

const script = join(import.meta.dirname, 'on-server.ts');
const onServer = (props: object) =>
  execFileSync(process.execPath, [script, JSON.stringify(props)], { encoding: 'utf8' });

afterEach(() => {
  vi.restoreAllMocks();
  document.body.replaceChildren();
});

test.each<[string, string, object, boolean?]>([
  ['a whole page', page, {}],
  ['footnotes', 'One[^1] and *two*.\n\n[^1]: Note.\n\nEnd', { footnotes: true }],
  ['your parts', 'a ~~b~~ c\n\n> *d* e', {}, true],
  ['text next to a tag', 'a <x>b</x> c', { tags: { x: {} } }],
])('takes over the elements of the server: %s', (_, start, options, own) => {
  const warn = vi.spyOn(console, 'warn');
  const error = vi.spyOn(console, 'error');
  const root = document.createElement('div');
  root.innerHTML = onServer({ text: start, options, own });
  document.body.append(root);
  const html = normal(root.innerHTML);
  const before = [...root.querySelectorAll('*')];
  expect(before.length).toBeGreaterThan(0);

  // What `generateHydrationScript` leaves on the page.
  Object.assign(globalThis, { _$HY: { events: [], completed: new WeakSet(), r: {} } });
  const [text, setText] = createSignal(start);
  const dispose = hydrate(
    () =>
      createComponent(Markdown, {
        get text() {
          return text();
        },
        options,
        ...(own && { part }),
      }),
    root,
  );
  flush();
  expect(normal(root.innerHTML)).toBe(html);
  const now = [...root.querySelectorAll('*')];
  expect(now.length).toBe(before.length);
  expect(now.every((element, i) => element === before[i])).toBe(true);

  setText(`${start}\n\nMore **text`);
  flush();
  expect([...root.querySelectorAll('p')].some((p) => p.textContent === 'More text')).toBe(true);
  // The notes come last, so a new block moves them.
  const lost = before.filter((element) => !root.contains(element) && !element.closest('section'));
  expect(lost).toEqual([]);
  expect(warn).not.toHaveBeenCalled();
  expect(error).not.toHaveBeenCalled();
  dispose();
});
