import {
  type ComponentProps,
  type ComponentType,
  type CSSProperties,
  createContext,
  createElement,
  type MouseEvent,
  type ReactNode,
  useLayoutEffect as useBrowserLayoutEffect,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import { type CodeBlockProps, type Components, Markdown, type MarkdownProps } from './index.js';
import {
  type Controls,
  CopyButton,
  download,
  labels as english,
  Frame,
  IconButton,
  type Icons,
  type Kit,
  KitContext,
  type Labels,
  Overlay,
  useControl,
} from './kit.js';
import { Lines } from './lines.js';
import { readTable, toCsv, toMarkdown } from './table.js';

export type { Controls, IconName, Icons, Labels } from './kit.js';

export interface AnimationOptions {
  /** How new words appear. `fade` by default. */
  effect?: 'fade' | 'blur' | 'slide';
  /** Milliseconds for one word. 150 by default. */
  duration?: number;
  /** Milliseconds between two words that arrive together. 20 by default. */
  stagger?: number;
}

export interface StyledMarkdownProps extends Omit<MarkdownProps, 'parseIncompleteMarkdown'> {
  /** True while more text arrives. Turn it off with the last update. */
  streaming?: boolean | undefined;
  /** A mark at the end while text arrives. */
  caret?: boolean | undefined;
  /** New words fade in while text arrives. */
  animated?: boolean | AnimationOptions | undefined;
  /** The buttons on tables, code, diagrams and pictures. All of them by default. */
  controls?: boolean | Controls | undefined;
  /** Shows numbers before the lines of code. True by default. */
  lineNumbers?: boolean | undefined;
  /** Higher blocks of code scroll. 400 pixels by default, `none` for no limit. */
  codeMaxHeight?: number | string | undefined;
  /** Higher tables scroll. No limit by default. */
  tableMaxHeight?: number | string | undefined;
  /**
   * Asks before a link to another site opens. True by default. With a function, only links for
   * which it returns false are asked about. It gets `//example.com` with the protocol of the page.
   */
  confirmLinks?: boolean | ((url: string) => boolean | Promise<boolean>) | undefined;
  /**
   * Shows pictures. The address of a picture can carry what the model knows to any server, so
   * they are off by default. With a function, only pictures for which it returns true are shown.
   */
  images?: boolean | ((url: string) => boolean) | undefined;
  /** Your words for the buttons and dialogs. */
  labels?: Partial<Labels> | undefined;
  /** Your icons for the buttons. */
  icons?: Icons | undefined;
  /** The name of downloaded files, without the ending. `download` by default. */
  filename?: string | undefined;
  /** `auto` finds out the direction of every paragraph. */
  dir?: 'ltr' | 'rtl' | 'auto' | undefined;
  className?: string | undefined;
  style?: CSSProperties | undefined;
}

interface Behavior {
  highlight: ComponentType<CodeBlockProps> | undefined;
  images: boolean | ((url: string) => boolean);
  animation: AnimationOptions;
  /** Asks about an address, or opens it. */
  ask: ((url: string) => Promise<void>) | undefined;
}

const BehaviorContext = createContext<Behavior>({
  highlight: undefined,
  images: false,
  animation: {},
  ask: undefined,
});

/** `Markdown` with a finished look: styles, buttons, and a check before a link opens. */
export function StyledMarkdown({
  children,
  streaming = false,
  caret = false,
  animated = false,
  controls = true,
  lineNumbers = true,
  codeMaxHeight = 400,
  tableMaxHeight,
  confirmLinks = true,
  images = false,
  labels,
  icons,
  filename = 'download',
  dir,
  className,
  style,
  components,
  highlight,
  ...props
}: StyledMarkdownProps): ReactNode {
  const [link, setLink] = useState<string>();
  const moving = streaming && !!animated;

  // What is written in place is a new object every time, and would draw everything again.
  const kit = useStable<Kit>({
    labels: { ...english, ...labels },
    icons: icons ?? {},
    controls,
    filename,
    codeMaxHeight,
    tableMaxHeight,
    lineNumbers,
  });
  const check = useLatest(confirmLinks);
  const ask = useMemo(
    () => async (url: string) => {
      const { current } = check;
      let known = !current;
      try {
        if (typeof current === 'function') known = await current(url);
      } catch {
        // Without an answer, the reader decides.
      }
      if (known) window.open(url, '_blank', 'noopener,noreferrer');
      else setLink(url);
    },
    [check],
  );
  const allowed = useLatest(images);
  const allow = useMemo(
    () => (url: string) =>
      typeof allowed.current === 'function' ? allowed.current(url) : allowed.current,
    [allowed],
  );
  const behavior = useStable<Behavior>({
    highlight,
    images: images ? allow : false,
    animation: typeof animated === 'object' ? animated : {},
    ask: confirmLinks ? ask : undefined,
  });
  const all = useMemo<Components>(
    () => ({
      ...own,
      ...(dir === 'auto' && directed),
      ...(moving && { text: Words }),
      ...components,
    }),
    [dir, moving, components],
  );
  return (
    <KitContext.Provider value={kit}>
      <BehaviorContext.Provider value={behavior}>
        <div
          className={className ? `deltadown ${className}` : 'deltadown'}
          style={style}
          dir={dir === 'auto' ? undefined : dir}
          data-caret={streaming && caret ? '' : undefined}
        >
          <Markdown {...props} components={all} parseIncompleteMarkdown={streaming}>
            {children}
          </Markdown>
          {link !== undefined && (
            <LinkDialog
              url={link}
              onClose={() => {
                setLink(undefined);
              }}
            />
          )}
        </div>
      </BehaviorContext.Provider>
    </KitContext.Provider>
  );
}

/* oxlint-disable react/refs -- The result depends only on the values so far, so a render that React throws away does no harm. */
/** Keeps the previous object while the values in it are the same, at any depth. */
function useStable<T extends object>(next: T): T {
  const lastRef = useRef(next);
  if (!same(lastRef.current, next)) lastRef.current = next;
  return lastRef.current;
}
/* oxlint-enable react/refs */

function same(a: unknown, b: unknown): boolean {
  if (Object.is(a, b)) return true;
  if (typeof a !== 'object' || typeof b !== 'object' || !a || !b) return false;
  if (Object.getPrototypeOf(a) !== Object.prototype) return false;
  const [x, y] = [a as Record<string, unknown>, b as Record<string, unknown>];
  const keys = Object.keys(x);
  return keys.length === Object.keys(y).length && keys.every((key) => same(x[key], y[key]));
}

function useLatest<T>(value: T) {
  const ref = useRef(value);
  useLayoutEffect(() => {
    ref.current = value;
  });
  return ref;
}

const useLayoutEffect = typeof window === 'undefined' ? useEffect : useBrowserLayoutEffect;

// Links

/**
 * An address that can lead to another site. Like a browser, it takes a backslash for a slash, and
 * skips control characters and spaces before the address, and tabs and line breaks in it.
 */
const outside = /^[^!-\uffff]*(?:https?:|[/\\][\t\n\r]*[/\\])/i;

function Link({ href = '', children, ...props }: ComponentProps<'a'>) {
  const { ask } = useContext(BehaviorContext);
  if (!outside.test(href))
    return (
      <a {...props} href={href}>
        {children}
      </a>
    );
  const onClick = (event: MouseEvent<HTMLAnchorElement>) => {
    // The link itself knows where the browser would go.
    const link = event.currentTarget;
    if (!ask || link.origin === window.location.origin) return;
    event.preventDefault();
    // `new URL(url)` in the function of the user needs the protocol.
    void ask(/^https?:/i.test(href) ? href : link.href);
  };
  return (
    <a {...props} href={href} target="_blank" rel="noopener noreferrer" onClick={onClick}>
      {children}
    </a>
  );
}

function LinkDialog({ url, onClose }: { url: string; onClose: () => void }) {
  const { labels } = useContext(KitContext);
  return (
    <Overlay kind="dialog" label={labels.linkQuestion} onClose={onClose}>
      <p data-md="address">{url}</p>
      <div data-md="choices">
        <CopyButton copy={() => navigator.clipboard.writeText(url)} label={labels.copyLink} />
        <button type="button" data-md="choice" onClick={onClose}>
          {labels.cancel}
        </button>
        <a
          href={url}
          target="_blank"
          rel="noopener noreferrer"
          data-md="choice"
          data-main=""
          onClick={onClose}
        >
          {labels.open}
        </a>
      </div>
    </Overlay>
  );
}

// Pictures

function Picture({ src, alt = '', ...props }: ComponentProps<'img'>) {
  const { images } = useContext(BehaviorContext);
  const { labels, filename } = useContext(KitContext);
  const button = useControl('image', 'download');
  const [failed, setFailed] = useState(false);
  const url = src ?? '';
  if (!url || failed || !(typeof images === 'function' ? images(url) : images)) return alt;
  const save = async () => {
    try {
      const response = await fetch(url);
      const blob = await response.blob();
      const name = /([^/?#]+\.\w{2,5})(?:[?#]|$)/.exec(url)?.[1];
      download(name ?? `${filename}.${blob.type.split('/')[1]?.split('+')[0] ?? 'png'}`, blob);
    } catch {
      // Another site can forbid to read the file, but the reader can still save it there.
      window.open(url, '_blank', 'noopener,noreferrer');
    }
  };
  return (
    <span data-md="picture">
      <img
        {...props}
        src={url}
        alt={alt}
        loading="lazy"
        onError={() => {
          setFailed(true);
        }}
      />
      {button && (
        <IconButton
          icon="download"
          label={labels.download}
          onClick={() => {
            void save();
          }}
        />
      )}
    </span>
  );
}

// Code

const endings: Record<string, string> = {
  bash: 'sh',
  csharp: 'cs',
  javascript: 'js',
  kotlin: 'kt',
  markdown: 'md',
  python: 'py',
  ruby: 'rb',
  rust: 'rs',
  shell: 'sh',
  typescript: 'ts',
};

function CodeBlock(props: CodeBlockProps) {
  const { code, language, meta, done } = props;
  const { highlight: Highlight } = useContext(BehaviorContext);
  const { labels, codeMaxHeight, lineNumbers, filename } = useContext(KitContext);
  const [copy, save] = [useControl('code', 'copy'), useControl('code', 'download')];
  const latest = useLatest(code);
  const name = language.toLowerCase();
  const ending = endings[name] ?? (/^[a-z0-9]{1,8}$/.test(name) ? name : 'txt');
  const first = Number(/startLine=(\d+)/.exec(meta)?.[1] ?? 1);
  return (
    <Frame
      kind="code"
      title={language}
      buttons={
        <>
          {save && (
            <IconButton
              icon="download"
              label={labels.download}
              disabled={!done}
              onClick={() => {
                download(`${filename}.${ending}`, `${latest.current}\n`);
              }}
            />
          )}
          {copy && <CopyButton copy={() => navigator.clipboard.writeText(latest.current)} />}
        </>
      }
    >
      {/* biome-ignore lint/a11y/noNoninteractiveTabindex: The keyboard has to scroll it. */}
      <pre tabIndex={0} style={{ maxHeight: codeMaxHeight }} dir="ltr">
        <code
          className={language ? `language-${language}` : undefined}
          data-numbers={lineNumbers ? '' : undefined}
          style={first === 1 ? undefined : { counterReset: `line ${String(first - 1)}` }}
        >
          {Highlight ? <Highlight {...props} /> : <Lines lines={code.split('\n')} />}
        </code>
      </pre>
    </Frame>
  );
}

// Tables

function Table({ children, ...props }: ComponentProps<'table'>) {
  const { labels, tableMaxHeight, filename } = useContext(KitContext);
  const [copy, save] = [useControl('table', 'copy'), useControl('table', 'download')];
  const large = useControl('table', 'fullscreen');
  const [open, setOpen] = useState(false);
  const ref = useRef<HTMLTableElement>(null);
  const table = (
    <table {...props} ref={ref}>
      {children}
    </table>
  );
  const rows = () => (ref.current ? readTable(ref.current) : []);
  if (!copy && !save && !large) return <div data-md="scroll">{table}</div>;
  const buttons = (
    <>
      {save && (
        <IconButton
          icon="download"
          label={labels.download}
          // Excel reads a file as UTF-8 only with this mark at its start.
          onClick={() => {
            download(`${filename}.csv`, `\ufeff${toCsv(rows())}`, 'text/csv');
          }}
        />
      )}
      {copy && <CopyButton copy={() => copyTable(rows())} />}
    </>
  );
  return (
    <>
      <Frame
        kind="table"
        buttons={
          <>
            {buttons}
            {large && (
              <IconButton
                icon="fullscreen"
                label={labels.fullscreen}
                onClick={() => {
                  setOpen(true);
                }}
              />
            )}
          </>
        }
      >
        {/* biome-ignore lint/a11y/noNoninteractiveTabindex: The keyboard has to scroll it. */}
        <div data-md="scroll" tabIndex={0} style={{ maxHeight: tableMaxHeight }}>
          {table}
        </div>
      </Frame>
      {open && (
        <Overlay
          kind="screen"
          label={labels.fullscreen}
          buttons={buttons}
          onClose={() => {
            setOpen(false);
          }}
        >
          <div data-md="scroll">
            <table {...props}>{children}</table>
          </div>
        </Overlay>
      )}
    </>
  );
}

const escapeHtml = (text: string) =>
  text.replace(/[&<>"]/g, (char) => `&#${String(char.charCodeAt(0))};`).replaceAll('\n', '<br>');

/** Pasted into a spreadsheet or a document it is a table, and into plain text it is Markdown. */
async function copyTable(rows: string[][]): Promise<void> {
  const text = toMarkdown(rows);
  if (typeof ClipboardItem === 'undefined') return navigator.clipboard.writeText(text);
  const body = rows
    .map((row, i) => {
      const tag = i ? 'td' : 'th';
      return `<tr>${row.map((cell) => `<${tag}>${escapeHtml(cell)}</${tag}>`).join('')}</tr>`;
    })
    .join('');
  await navigator.clipboard.write([
    new ClipboardItem({
      'text/plain': new Blob([text], { type: 'text/plain' }),
      'text/html': new Blob([`<table>${body}</table>`], { type: 'text/html' }),
    }),
  ]);
}

// New words

interface Piece {
  text: string;
  /** Milliseconds until it appears. Undefined for text that is simply there. */
  delay?: number;
  /** When it has appeared. */
  end: number;
  key: number;
}

/* oxlint-disable react/refs, react/purity -- What moves depends on the time and on what is on screen. */
/** Text of which only the new part moves. What has appeared is plain text again. */
function Words({ children: text }: { children: string }) {
  const { effect = 'fade', duration = 150, stagger = 20 } = useContext(BehaviorContext).animation;
  const lastRef = useRef<{ text: string; pieces: Piece[]; key: number }>(undefined);
  const now = useMemo(() => {
    const before = lastRef.current;
    if (before?.text === text) return before;
    const time = performance.now();
    if (before && !text.startsWith(before.text))
      return { text, pieces: [{ text, end: 0, key: 0 }], key: 1 };
    const pieces: Piece[] = [];
    let settled = '';
    for (const piece of before?.pieces ?? []) {
      if (!pieces.length && piece.end <= time) settled += piece.text;
      else pieces.push(piece);
    }
    if (settled) pieces.unshift({ text: settled, end: 0, key: -1 });
    let key = before?.key ?? 0;
    const words = text.slice(before?.text.length ?? 0).match(/\s*\S+\s*|\s+/g) ?? [];
    for (const [i, word] of words.entries()) {
      // A fast stream must not fall behind its own text.
      const delay = Math.min(i * stagger, 320);
      pieces.push({ text: word, delay, end: time + delay + duration, key: key++ });
    }
    return { text, pieces, key };
  }, [text, duration, stagger]);
  useLayoutEffect(() => {
    lastRef.current = now;
  }, [now]);
  return now.pieces.map(({ text, delay, key }) =>
    delay === undefined ? (
      text
    ) : (
      <span
        key={key}
        data-md={effect}
        style={{ animationDuration: `${String(duration)}ms`, animationDelay: `${String(delay)}ms` }}
      >
        {text}
      </span>
    ),
  );
}

// `dir="auto"` looks at the text of the element itself.
const directed = Object.fromEntries(
  ['p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li', 'td', 'th'].map((name) => [
    name,
    (props: object) => createElement(name, { dir: 'auto', ...props }),
  ]),
) as Components;

const own: Components = { a: Link, img: Picture, codeBlock: CodeBlock, table: Table };
