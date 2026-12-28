import { act, type ReactNode, StrictMode } from 'react';
import { createRoot, hydrateRoot } from 'react-dom/client';
import { renderToStaticMarkup, renderToString } from 'react-dom/server';
import rehypeSlug from 'rehype-slug';
import remarkBreaks from 'remark-breaks';
import remarkMath from 'remark-math';
import { createHighlighter, createJavaScriptRegexEngine } from 'shiki';
import githubDark from 'shiki/themes/github-dark.mjs';
import github from 'shiki/themes/github-light.mjs';
import { afterEach, describe, expect, test, vi } from 'vitest';
import { createHighlight } from '../src/code.js';
import { html } from '../src/html.js';
import { type CodeBlockProps, Markdown, type MathProps } from '../src/index.js';
import { Formula } from '../src/math.js';
import { Diagram } from '../src/mermaid.js';
import { toCsv, toMarkdown } from '../src/table.js';
import { StyledMarkdown } from '../src/ui.js';
import { createPlugins } from '../src/unified.js';

vi.stubGlobal('IS_REACT_ACT_ENVIRONMENT', true);
afterEach(() => vi.restoreAllMocks());

const draw = (node: ReactNode) => renderToStaticMarkup(node);
const drawHtml = (text: string) => draw(<Markdown html={html}>{text}</Markdown>);

function mount() {
  const element = document.createElement('div');
  const root = createRoot(element);
  return {
    element,
    draw: (node: ReactNode) => {
      act(() => {
        root.render(node);
      });
    },
  };
}

describe('html', () => {
  test.each([
    ['H<sub>2</sub>O', '<p>H<sub>2</sub>O</p>'],
    ['<b>a *b*</b> c', '<p><b>a <em>b</em></b> c</p>'],
    ['<b>open *text*', '<p><b>open <em>text</em></b></p>'],
    ['a</b> c', '<p>a c</p>'],
    ['<font color=red>a</font>', '<p>a</p>'],
    [
      '<details open>\n<summary>A &amp; B</summary>\n\n- c\n\n</details>\n\nd',
      '<details open="">\n<summary>A &amp; B</summary><ul><li>c</li></ul></details><p>d</p>',
    ],
    [
      '<table><tr><td colspan="2">a<td>b</table>',
      '<table><tbody><tr><td colSpan="2">a</td><td>b</td></tr></tbody></table>',
    ],
    ['<ul><li>a<li>b</ul>', '<ul><li>a</li><li>b</li></ul>'],
    ['<p align="center">a\n\nb', '<p style="text-align:center">a</p><p>b</p>'],
    ['<tr><td>a', 'a'],
    ['<!-- a -->b', 'b'],
    ['a <a href="/x" onclick="y()" target=t>b</a>', '<p>a <a href="/x">b</a></p>'],
  ])('draws %j', (source, expected) => {
    expect(drawHtml(source)).toBe(expected);
  });

  test.each([
    '<script>alert(1)</script>',
    '<style>*{display:none}</style>',
    '<iframe src="https://evil.example"></iframe>',
    '<svg onload=alert(1)><script>alert(1)</script></svg>',
    '<math><mtext><img src=x onerror=alert(1)></mtext></math>',
    '<template><b>a</b></template>',
    '<!--><script>alert(1)</script-->',
    '<object data="x"><param></object>',
  ])('shows nothing of %j', (source) => {
    expect(drawHtml(source).replace(/<\/?p>/g, '')).toBe('');
  });

  test.each([
    '<a href="javascript:alert(1)">a</a>',
    '<a href=" jAvascript&colon;alert(1)">a</a>',
    '<a href="java&#10;script:alert(1)">a</a>',
    '<a href="&#1;javascript:alert(1)">a</a>',
    '<a href="data:text/html,a">a</a>',
    '<b onclick="alert(1)" style="position:fixed" class="x" id="y">a</b>',
    '<form action="//evil.example"><button formaction="//evil.example">a</button></form>',
    '<b\nonclick=alert(1)//>a</b>',
    '<img src="https://evil.example/?q=secret" alt="a">',
    '<base href="//evil.example">a',
    '<a href="//ok.example" srcdoc="<script>">a</a>',
  ])('leaves only what is safe of %j', (source) => {
    const drawn = drawHtml(`x ${source}`);
    const page = document.createElement('div');
    page.innerHTML = drawn;
    expect(page.textContent).toBe('x a');
    for (const element of page.querySelectorAll('*'))
      for (const { name, value } of element.attributes) {
        expect(name).toBe('href');
        expect(value).toBe('//ok.example');
      }
  });

  test('what is no tag for Markdown is text', () => {
    expect(drawHtml('<SCRIPT/src=//evil.example>a')).toBe(
      '<p>&lt;SCRIPT/src=//evil.example&gt;a</p>',
    );
  });

  test('is text without the reader', () => {
    expect(draw(<Markdown>{'<b>a</b>'}</Markdown>)).toBe('<p>&lt;b&gt;a&lt;/b&gt;</p>');
  });

  test('half a tag is not shown while text arrives', () => {
    const { element, draw } = mount();
    const text = 'a <b>c</b>\n\n<details><summary>d</summary>\n\ne\n\n</details>';
    for (let end = 1; end <= text.length; end++) {
      draw(<Markdown html={html}>{text.slice(0, end)}</Markdown>);
      expect(element.textContent).not.toMatch(/[<>]/);
    }
    expect(element.querySelector('details p')?.textContent).toBe('e');
  });
});

describe('footnotes', () => {
  const options = { footnotes: true };
  const text = 'A[^b] and[^a].\n\n[^a]: Second\n[^b]: **First**';

  test('are linked, numbered and listed at the end', () => {
    const page = document.createElement('div');
    page.innerHTML = draw(<Markdown options={options}>{text}</Markdown>);
    const [one, two] = page.querySelectorAll('sup a');
    const notes = page.querySelectorAll('[data-footnotes] li');
    expect([one, two].map((a) => a?.textContent)).toEqual(['1', '2']);
    expect([...notes].map((note) => note.textContent)).toEqual(['First', 'Second']);
    expect(one?.getAttribute('href')).toBe(`#${String(notes[0]?.id)}`);
    expect(two?.getAttribute('href')).toBe(`#${String(notes[1]?.id)}`);
  });

  test('wait for their note, and are text if it never comes', () => {
    const node = (open: boolean, text: string) =>
      draw(
        <Markdown options={options} parseIncompleteMarkdown={open}>
          {text}
        </Markdown>,
      );
    expect(node(true, 'A[^1] b')).toBe('<p>A<sup>1</sup> b</p>');
    expect(node(false, 'A[^1] b')).toBe('<p>A[^1] b</p>');
    expect(node(true, 'All [^abc] b')).toBe('<p>All [^abc] b</p>');
    expect(node(true, 'A[^1')).toBe('<p>A</p>');
  });

  test('two texts on a page have different ids', () => {
    const page = document.createElement('div');
    page.innerHTML = draw(
      <>
        <Markdown options={options}>{text}</Markdown>
        <Markdown options={options}>{text}</Markdown>
      </>,
    );
    const ids = [...page.querySelectorAll('[id]')].map((element) => element.id);
    expect(new Set(ids).size).toBe(4);
  });

  test('a new note draws only the references again', () => {
    let count = 0;
    const p = (props: { children?: ReactNode }) => {
      count++;
      return <p {...props} />;
    };
    const { draw } = mount();
    draw(
      <Markdown options={options} components={{ p }}>
        {'A[^1]\n\nB\n\n'}
      </Markdown>,
    );
    count = 0;
    draw(
      <Markdown options={options} components={{ p }}>
        {'A[^1]\n\nB\n\n[^1]: C'}
      </Markdown>,
    );
    expect(count).toBe(1);
  });
});

describe('formulas', () => {
  const options = { math: true };

  test('go to the component, or stay as they were written', () => {
    const seen: MathProps[] = [];
    const text = 'A \\(x\\)\n\n$$\ny\n$$';
    const math = (props: MathProps) => {
      seen.push(props);
      return null;
    };
    draw(
      <Markdown options={options} components={{ math }}>
        {text}
      </Markdown>,
    );
    expect(seen).toEqual([
      { text: 'x', display: false, done: true },
      { text: 'y', display: true, done: true },
    ]);
    expect(draw(<Markdown options={options}>{text}</Markdown>)).toBe(
      '<p>A <code>\\(x\\)</code></p><pre><code>$$\ny\n$$</code></pre>',
    );
  });

  test('KaTeX keeps the last good picture of an open formula', () => {
    const { element, draw } = mount();
    const show = (text: string, done = false) => {
      draw(<Formula text={text} display={false} done={done} />);
    };
    show('x');
    const before = element.innerHTML;
    show('x + \\frac{');
    expect(element.innerHTML).toBe(before);
    show('x + \\frac{1}{2}', true);
    expect(element.querySelector('.mfrac')).toBeTruthy();
    show('\\frac{', true);
    expect(element.querySelector('code')?.textContent).toBe('\\frac{');
  });

  test('a formula cannot make links or load pictures', () => {
    for (const text of [
      '\\href{javascript:alert(1)}{a}',
      '\\includegraphics{https://evil.example/a.png}',
      '\\htmlStyle{position:fixed}{a}',
      '<img src=x onerror=alert(1)>',
    ]) {
      const page = document.createElement('div');
      page.innerHTML = draw(<Formula text={text} display={false} done />);
      expect(page.querySelector('a, img, [onerror], [style*="fixed"]')).toBeNull();
    }
  });
});

describe('code', () => {
  test('knows language, details and end', () => {
    const seen: CodeBlockProps[] = [];
    const codeBlock = (props: CodeBlockProps) => {
      seen.push(props);
      return null;
    };
    const show = (text: string) => draw(<Markdown components={{ codeBlock }}>{text}</Markdown>);
    show('```ts title="a"\nb');
    show('```ts title="a"\nb\n```');
    show('~~~~\nb\n~~~\n~~~~');
    show('    b');
    expect(seen).toEqual([
      { code: 'b', language: 'ts', meta: 'title="a"', done: false },
      { code: 'b', language: 'ts', meta: 'title="a"', done: true },
      { code: 'b\n~~~', language: '', meta: '', done: true },
      { code: 'b', language: '', meta: '', done: true },
    ]);
  });

  test('ends with its last line, also in lists and quotes', () => {
    const codeBlock = ({ done }: CodeBlockProps) => (done ? 'done' : 'open');
    const show = (text: string) =>
      document
        .createRange()
        .createContextualFragment(draw(<Markdown components={{ codeBlock }}>{text}</Markdown>))
        .textContent;
    for (const start of [
      '```\na\n',
      '- ```\n  a\n  ',
      '> ```\n> a\n> ',
      '1. b\n\n   ```\n   a\n   ',
    ]) {
      expect(show(`${start}\`\``)).toMatch(/open$/);
      expect(show(`${start}\`\`\``)).toMatch(/done$/);
    }
    expect(show('````\na\n```')).toBe('open');
  });

  test('a language has its own component, and names of objects are no languages', () => {
    const languages = { mermaid: ({ code }: CodeBlockProps) => <i>{code}</i> };
    const show = (text: string) => draw(<Markdown languages={languages}>{text}</Markdown>);
    expect(show('```mermaid\na\n```')).toBe('<i>a</i>');
    expect(show('```constructor\na\n```')).toContain('language-constructor');
  });

  test('a language can have a name of your own', async () => {
    const Highlight = createHighlight({
      themes: { light: github, dark: githubDark },
      languages: { page: () => import('shiki/langs/vue.mjs') },
    });
    const { element, draw } = mount();
    draw(<Highlight code="<b>a</b>" language="page" meta="" done />);
    await vi.waitFor(async () => {
      await act(() => Promise.resolve());
      expect(element.querySelectorAll('[style]').length).toBeGreaterThan(2);
    });
  });

  test.each([
    [
      'ts',
      'const a = `x\n${b /* c\n d */}`;\n\n// e\nfunction f<T>(g: T) {\n  return /h/.test(g);\n}\n',
    ],
    ['md', '# a *b* c\n\n**d *e***  [f](g) ~~h~~\n\n- `i`\n> j'],
  ])('line by line has the same colors as all at once: %s', async (lang, code) => {
    const Highlight = createHighlight({
      themes: { light: github, dark: githubDark },
      languages: {
        ts: () => import('shiki/langs/typescript.mjs'),
        md: () => import('shiki/langs/markdown.mjs'),
      },
    });
    const complaints = vi.spyOn(console, 'error');
    const { element, draw } = mount();
    const show = (text: string) => {
      draw(<Highlight code={text} language={lang} meta="" done={false} />);
    };
    show(code);
    await vi.waitFor(async () => {
      await act(() => Promise.resolve());
      expect(element.querySelector('[style]')).toBeTruthy();
    });
    const shiki = await createHighlighter({
      langs: [lang],
      themes: ['github-light', 'github-dark'],
      engine: createJavaScriptRegexEngine(),
    });
    const themes = { light: 'github-light', dark: 'github-dark' };
    const colors = (root: Element) =>
      [...root.querySelectorAll('.line > span')]
        .filter((span) => span.textContent.trim())
        .map((span) => [
          span.textContent,
          (span.getAttribute('style') ?? '')
            .toLowerCase()
            .replaceAll('--shiki-light-', '')
            .replaceAll(' ', '')
            .split(';')
            .filter(Boolean)
            .sort(),
        ]);
    for (let end = 1; end <= code.length; end++) {
      show(code.slice(0, end));
      const page = document.createElement('div');
      page.innerHTML = shiki.codeToHtml(code.slice(0, end), { lang, themes });
      expect(colors(element)).toEqual(colors(page));
      expect(element.textContent).toBe(`${code.slice(0, end)}\n`);
    }
    expect(complaints.mock.calls.filter(([text]) => !String(text).includes('act('))).toEqual([]);
  });
});

test('plugins draw the blocks they are for', () => {
  const block = createPlugins({
    remarkPlugins: [remarkBreaks, remarkMath],
    rehypePlugins: [rehypeSlug],
    test: (source) => /^#|\$/.test(source),
  });
  expect(
    draw(
      <Markdown block={block}>
        {'# A b\n\n$x$\ny ![p](https://evil.example) [a](javascript:b)\n\nz\ny'}
      </Markdown>,
    ),
  ).toBe(
    '<h1 id="a-b">A b</h1><p><code class="language-math math-inline">x</code><br/>\ny p <a>a</a></p><p>z\ny</p>',
  );
});

describe('tables', () => {
  test('are written as CSV and Markdown', () => {
    const rows = [
      ['a', 'b|c'],
      ['1,000', 'd "e"\nf'],
      ['=SUM(A1)', '-5.2%'],
      ['+cmd|x', '@a'],
    ];
    expect(toCsv(rows)).toBe('a,b|c\r\n"1,000","d ""e""\nf"\r\n\'=SUM(A1),-5.2%\r\n\'+cmd|x,\'@a');
    expect(toMarkdown(rows.slice(0, 2))).toBe(
      '| a | b\\|c |\n| --- | --- |\n| 1,000 | d "e"<br>f |',
    );
  });
});

describe('the styled component', () => {
  test('shows pictures only when it may', () => {
    const show = (images?: boolean | ((url: string) => boolean)) =>
      draw(
        <StyledMarkdown images={images}>
          {'![a](https://a.example/x.png) ![b](https://b.example/y.png)'}
        </StyledMarkdown>,
      );
    expect(show()).not.toContain('<img');
    expect(show(true).match(/<img/g)).toHaveLength(2);
    expect(show((url) => url.startsWith('https://a.example/')).match(/src="[^"]*"/g)).toEqual([
      'src="https://a.example/x.png"',
    ]);
  });

  // Browsers read a backslash as a slash, and skip tabs, line breaks and what is before the address.
  // The protocol is the one of the page.
  test.each([
    ['https://example.com/a', 'https://example.com/a'],
    ['https://example.com', 'https://example.com'],
    ['//example.com', 'http://example.com/'],
    ['//example.com/a?b#c', 'http://example.com/a?b#c'],
    ['///example.com', 'http://example.com/'],
    [String.raw`/\\example.com`, 'http://example.com/'],
    [String.raw`\\/example.com`, 'http://example.com/'],
    [String.raw`\\\\example.com`, 'http://example.com/'],
    ['/&#9;/example.com', 'http://example.com/'],
    ['/&#10;&#13;/example.com', 'http://example.com/'],
    ['&#1;//example.com', 'http://example.com/'],
    ['&#32;//example.com', 'http://example.com/'],
  ])('asks before %s opens', async (address, url) => {
    const open = vi.spyOn(window, 'open').mockReturnValue(null);
    const known = vi.fn((url: string) => new URL(url).hostname === 'known.example');
    const { element, draw } = mount();
    draw(<StyledMarkdown confirmLinks={known}>{`[a](${address})`}</StyledMarkdown>);
    const link = element.querySelector('a');
    expect(link?.target).toBe('_blank');
    expect(link?.rel).toBe('noopener noreferrer');
    const click = new MouseEvent('click', { bubbles: true, cancelable: true });
    await act(() => {
      link?.dispatchEvent(click);
      return Promise.resolve();
    });
    expect(click.defaultPrevented).toBe(true);
    expect(known.mock.calls).toEqual([[url]]);
    expect(open).not.toHaveBeenCalled();
    expect(element.querySelector('[data-md=address]')?.textContent).toBe(url);
  });

  test('opens a known site at once, also without a protocol', async () => {
    const open = vi.spyOn(window, 'open').mockReturnValue(null);
    const { element, draw } = mount();
    draw(
      <StyledMarkdown confirmLinks={(url) => new URL(url).hostname === 'example.com'}>
        {'[a](//example.com/b)'}
      </StyledMarkdown>,
    );
    await act(() => {
      element.querySelector('a')?.click();
      return Promise.resolve();
    });
    expect(open).toHaveBeenCalledTimes(1);
    expect(open.mock.calls[0]?.[0]).toBe('http://example.com/b');
    expect(element.querySelector('[data-md=address]')).toBeNull();
  });

  test('does not ask about the same site, however it is written', () => {
    const { element, draw } = mount();
    const known = vi.fn(() => false);
    const prevented: boolean[] = [];
    // Runs after React, and keeps the test from loading the page.
    element.addEventListener('click', (event) => {
      prevented.push(event.defaultPrevented);
      event.preventDefault();
    });
    for (const address of [window.location.href, `//${window.location.host}/a`]) {
      draw(<StyledMarkdown confirmLinks={known}>{`[a](${address})`}</StyledMarkdown>);
      act(() => {
        element.querySelector('a')?.click();
      });
    }
    expect(prevented).toEqual([false, false]);
    expect(known).not.toHaveBeenCalled();
  });

  test('leaves links to the same site as they are', () => {
    for (const address of [
      '/logout',
      '#id',
      '?a=//b',
      'a//b',
      './a',
      '/a//b',
      'mailto:a@b.example',
    ])
      expect(draw(<StyledMarkdown>{`[a](${address})`}</StyledMarkdown>)).toBe(
        `<div class="deltadown"><p><a href="${address}">a</a></p></div>`,
      );
  });

  test('draws nothing again for props written in place', () => {
    let count = 0;
    const p = (props: { children?: ReactNode }) => {
      count++;
      return <p {...props} />;
    };
    const { draw } = mount();
    const node = (text: string) => (
      <StyledMarkdown
        streaming
        animated={{ effect: 'blur' }}
        controls={{ table: { copy: false } }}
        labels={{ copy: 'Kopieren' }}
        confirmLinks={() => true}
        images={() => true}
        components={{ p }}
      >
        {text}
      </StyledMarkdown>
    );
    draw(node('a\n\nb'));
    count = 0;
    draw(node('a\n\nb c'));
    expect(count).toBe(1);
  });

  test('has only the buttons that are on', () => {
    const show = (controls: object | boolean) => {
      const page = document.createElement('div');
      page.innerHTML = draw(
        <StyledMarkdown controls={controls}>{'| a |\n|-|\n| b |\n\n```\nc\n```'}</StyledMarkdown>,
      );
      return [...page.querySelectorAll('button')].map((button) => button.title);
    };
    expect(show(true)).toEqual(['Download', 'Copy', 'Full screen', 'Download', 'Copy']);
    expect(show(false)).toEqual([]);
    expect(show({ table: false, code: { download: false } })).toEqual(['Copy']);
  });

  test('new words move, and are plain text once they have appeared', () => {
    let time = 1000;
    vi.spyOn(performance, 'now').mockImplementation(() => time);
    const { element, draw } = mount();
    const show = (text: string, streaming = true) => {
      draw(
        <StyledMarkdown animated streaming={streaming}>
          {text}
        </StyledMarkdown>,
      );
    };
    const moving = () => [...element.querySelectorAll('[data-md=fade]')].map((e) => e.textContent);
    show('One two');
    expect(moving()).toEqual(['One ', 'two']);
    show('One two three');
    expect(moving()).toEqual(['One ', 'two', ' three']);
    time += 1000;
    show('One two three four');
    expect(moving()).toEqual([' four']);
    expect(element.textContent).toBe('One two three four');
    show('One two three four', false);
    expect(element.innerHTML).toBe('<div class="deltadown"><p>One two three four</p></div>');
  });

  test('is the same from the server, and works in strict mode', async () => {
    const text = samples;
    const problems = vi.spyOn(console, 'error');
    const node = (streaming: boolean) => (
      <StrictMode>
        <StyledMarkdown
          animated
          caret
          images
          streaming={streaming}
          html={html}
          components={{ math: Formula }}
          languages={{ mermaid: Diagram }}
          options={{ math: true, footnotes: true }}
        >
          {text}
        </StyledMarkdown>
      </StrictMode>
    );
    for (const streaming of [false, true]) {
      const element = document.createElement('div');
      element.innerHTML = renderToString(node(streaming));
      const before = element.innerHTML;
      const recovered = vi.fn();
      const root = await act(() =>
        Promise.resolve(hydrateRoot(element, node(streaming), { onRecoverableError: recovered })),
      );
      expect(recovered).not.toHaveBeenCalled();
      expect(element.innerHTML).toBe(before);
      await act(() => {
        root.unmount();
        return Promise.resolve();
      });
    }
    // React 18 says this on a server, and here a server has a `window`.
    const real = problems.mock.calls.filter(([text]) => !String(text).includes('useLayoutEffect'));
    expect(real).toEqual([]);
  });

  test('every step is what a fresh drawing of the same text is', () => {
    const { element, draw } = mount();
    const node = (text: string) => (
      <StyledMarkdown
        streaming
        images
        html={html}
        components={{ math: Formula }}
        options={{ math: true, footnotes: true }}
      >
        {text}
      </StyledMarkdown>
    );
    const ids = (html: string) => html.replace(/[\w«»:-]*note-/g, 'note-');
    for (let end = 1; end <= samples.length; end++) {
      const fresh = mount();
      fresh.draw(node(samples.slice(0, end)));
      draw(node(samples.slice(0, end)));
      expect(ids(element.innerHTML)).toBe(ids(fresh.element.innerHTML));
    }
  });
});

const samples = `# A [link](https://a.example) ![b](/c.png)

d[^1] **e *f*** ~~g~~ \`h\`<br>i <b class="x">j</b>

- [x] k
  1. l

| m | n |
| - | -: |
| o | p\\|q |

\`\`\`ts startLine=3
r

s
\`\`\`

<details><summary>t</summary>

> u

</details>

[^1]: v **w**
[^2]: x

y[^2]
`;
