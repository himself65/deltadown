import assert from 'node:assert/strict';
import { Marked } from 'marked';
import { normal } from './html.js';
import { cjk, cjkOptions, page } from './samples.js';

/** A text on the page, drawn by one of the framework packages. */
export interface Mounted {
  /** The element that has only the drawn text in it. */
  element: Element;
  /** Draws the text and waits until it is on the page. */
  update(text: string, streaming: boolean): void | Promise<void>;
  unmount?(): void;
}

export interface Setup {
  options?: object;
  /** Draws pictures. */
  images?: boolean;
  /** Passes `html`. */
  html?: boolean;
  /** `stock` draws `<b data-done>text</b>` and `reference` draws `<cite title={url}>text</cite>`. */
  tags?: boolean;
  /** Passes `pendingTags`. */
  pendingTags?: boolean;
}

/** The empty comments of a framework are not part of the result. */
const inside = (element: Element) => element.innerHTML.replace(/<!--[\s\S]*?-->/g, '');

/**
 * What every framework package has to do. Run each of these as a test:
 * `test.each(conformance(mount))('%s', (_, run) => run())`.
 */
export function conformance(
  mount: (setup: Setup) => Mounted | Promise<Mounted>,
): [name: string, run: () => Promise<void>][] {
  const once = async (text: string, setup: Setup = {}, streaming = false) => {
    const mounted = await mount(setup);
    await mounted.update(text, streaming);
    const result = inside(mounted.element);
    mounted.unmount?.();
    return result;
  };
  const same = (actual: string, expected: string, message?: string) => {
    assert.equal(normal(actual), normal(expected), message);
  };

  const prefixes = async (text: string, options: object) => {
    const stream = await mount({ options, images: true });
    for (let end = 1; end <= text.length; end += 7) {
      const part = text.slice(0, end);
      for (const streaming of [false, true]) {
        await stream.update(part, streaming);
        const fresh = await once(part, { options, images: true }, streaming);
        same(inside(stream.element), fresh, JSON.stringify(part.slice(-40)));
      }
    }
    stream.unmount?.();
  };

  const safe: [text: string, expected: string][] = [
    ['[a](javascript:alert(1))', '<p>a</p>'],
    ['[a](&#106;avascript:alert(1))', '<p>a</p>'],
    ['[a](data:text/html,x)', '<p>a</p>'],
    ['[a](https://example.com)', '<p><a href="https://example.com">a</a></p>'],
    ['<me@example.com>', '<p><a href="mailto:me@example.com">me@example.com</a></p>'],
    ['![a *b*](https://example.com/c.png)', '<p>a b</p>'],
    ['a <img src=x onerror=alert(1)>', '<p>a &lt;img src=x onerror=alert(1)&gt;</p>'],
    ['<script>alert(1)</script>', '<p>&lt;script&gt;alert(1)&lt;/script&gt;</p>'],
    ['a<br/>b', '<p>a<br>b</p>'],
  ];

  return [
    [
      'draws what Marked draws',
      async () => {
        same(await once(page, { images: true }), new Marked().parse(page) as string);
      },
    ],
    ['draws every prefix like a new component would', () => prefixes(page, {})],
    ['draws every prefix of Chinese text', () => prefixes(cjk, cjkOptions)],
    [
      'keeps the elements of finished parts',
      async () => {
        const start = 'One.\n\nTwo.\n\n- a\n- b\n\n| a |\n| - |\n| 1 |\n| 2 |\n';
        const stream = await mount({});
        await stream.update(start, true);
        const query = () => [...stream.element.querySelectorAll('p, li, tr, td')];
        const before = query();
        let text = start;
        for (const chunk of ['| 3', ' |\n', '\nThe', ' end', ' of **it']) {
          text += chunk;
          await stream.update(text, true);
        }
        const now = query();
        assert.ok(before.length > 8 && before.every((element) => now.includes(element)));
        assert.equal(stream.element.querySelector('strong')?.textContent, 'it');
        stream.unmount?.();
      },
    ],
    [
      'keeps an element when its closing marks arrive',
      async () => {
        const stream = await mount({});
        await stream.update('a **bold', true);
        const strong = stream.element.querySelector('strong');
        assert.equal(strong?.textContent, 'bold');
        await stream.update('a **bold** move', true);
        assert.equal(stream.element.querySelector('strong'), strong);
        stream.unmount?.();
      },
    ],
    [
      'keeps a table and its cells when the header is complete',
      async () => {
        const stream = await mount({});
        await stream.update('One.\n\n| a | b', true);
        const query = () => [...stream.element.querySelectorAll('table, th')];
        const before = query();
        assert.equal(before.length, 3);
        for (const end of [' |', ' |\n| -', ' |\n| - | - |\n', ' |\n| - | - |\n| 1'])
          await stream.update(`One.\n\n| a | b${end}`, true);
        assert.deepEqual(query(), before);
        assert.equal(stream.element.querySelector('td')?.textContent, '1');
        await stream.update('One.\n\n| a | b |\nTwo', true);
        same(inside(stream.element), '<p>One.</p><p>| a | b |\nTwo</p>');
        stream.unmount?.();
      },
    ],
    [
      'follows text that is replaced',
      async () => {
        const stream = await mount({});
        for (const text of ['# One\n\ntwo', '# One\n\n2', '', 'Three', '- a', '# One\n\ntwo']) {
          await stream.update(text, true);
          same(inside(stream.element), await once(text, {}, true));
        }
        stream.unmount?.();
      },
    ],
    [
      'draws tags with components and updates them',
      async () => {
        const setup = { tags: true, options: { tags: { reference: { attributes: ['url'] } } } };
        const stream = await mount(setup);
        for (const [text, expected] of [
          ['Buy <sto', '<p>Buy </p>'],
          ['Buy <stock>AA', '<p>Buy <b data-done="false">AA</b></p>'],
          ['Buy <stock>A&amp;B</stock>.', '<p>Buy <b data-done="true">A&amp;B</b>.</p>'],
          [
            '<reference url="/a?b=1&amp;c=2">*1*</reference>',
            '<p><cite title="/a?b=1&amp;c=2">*1*</cite></p>',
          ],
        ] as const) {
          await stream.update(text, true);
          same(inside(stream.element), expected);
        }
        stream.unmount?.();
      },
    ],
    [
      'draws a tag that is still arriving, and keeps its element',
      async () => {
        const stream = await mount({ tags: true, pendingTags: true });
        const query = () => stream.element.querySelector('b');
        const start = 'Buy <stock';
        await stream.update(start, true);
        same(inside(stream.element), '<p>Buy </p>');
        await stream.update(`${start} from="https://exa`, true);
        const before = query();
        same(inside(stream.element), '<p>Buy <b data-done="false"></b></p>');
        await stream.update(`${start} from="https://example.com">AA`, true);
        same(inside(stream.element), '<p>Buy <b data-done="false">AA</b></p>');
        await stream.update(`${start} from="https://example.com">AAPL</stock>.`, true);
        same(inside(stream.element), '<p>Buy <b data-done="true">AAPL</b>.</p>');
        assert.ok(before && query() === before);
        // Nothing more comes.
        await stream.update(`${start} from="https://exa`, false);
        same(inside(stream.element), '<p>Buy </p>');
        stream.unmount?.();
      },
    ],
    [
      'shows the text of a tag without a component',
      async () => {
        const options = { tags: { stock: {} } };
        same(await once('<stock>AAPL</stock>', { options }), '<p>AAPL</p>');
      },
    ],
    [
      'draws footnotes',
      async () => {
        const options = { footnotes: true };
        const drawn = await once('One[^1].\n\n[^1]: Note.', { options });
        assert.match(
          drawn,
          /<sup><a href="#[^"]*note-1">1<\/a><\/sup>[\s\S]*<li[^>]*id="[^"]*note-1"/,
        );
      },
    ],
    [
      'draws HTML without what can run',
      async () => {
        const text = 'a <kbd onclick="x()">K</kbd> <script>alert(1)</script><b>c</b>';
        same(await once(text, { html: true }), '<p>a <kbd>K</kbd> <b>c</b></p>');
        const pre = await once('<pre>\na\nb</pre>', { html: true });
        assert.match(pre, /<pre[^>]*>a\nb<\/pre>/);
      },
    ],
    ...safe.map(([text, expected]): [string, () => Promise<void>] => [
      `is safe with ${text}`,
      async () => {
        same(await once(text), expected);
      },
    ]),
  ];
}
