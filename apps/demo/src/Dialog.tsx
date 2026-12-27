import { X } from 'lucide-react';
import { type ReactNode, useEffect, useRef, useState } from 'react';
import { count } from './format.ts';
import { maxLength } from './inputs.ts';

function Dialog({
  title,
  children,
  close,
}: {
  title: string;
  children: ReactNode;
  close: () => void;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const dialog = ref.current;
    dialog?.showModal();
    return () => dialog?.close();
  }, []);
  return (
    <dialog ref={ref} aria-labelledby="dialog-title" onCancel={close}>
      <header>
        <h2 id="dialog-title">{title}</h2>
        <button type="button" aria-label="Close" onClick={close}>
          <X size={20} />
        </button>
      </header>
      {children}
    </dialog>
  );
}

export function InputDialog({
  text,
  apply,
  close,
}: {
  text: string;
  apply: (value: string) => void;
  close: () => void;
}) {
  const [value, setValue] = useState(text);
  return (
    <Dialog title="Custom Markdown" close={close}>
      <p>Paste a stream to test locally. Your input stays in this tab.</p>
      <textarea
        spellCheck={false}
        value={value}
        aria-label="Markdown input"
        onChange={(event) => {
          setValue(event.target.value);
        }}
      />
      <footer>
        <span>
          {count(value.length)} / {count(maxLength)} UTF-16 units
        </span>
        <button
          type="button"
          className="primary"
          disabled={!value.length || value.length > maxLength}
          onClick={() => {
            apply(value);
          }}
        >
          Run benchmark
        </button>
      </footer>
    </Dialog>
  );
}

export function Guide({ type, close }: { type: 'api' | 'method'; close: () => void }) {
  if (type === 'api')
    return (
      <Dialog title="API guide" close={close}>
        <p>
          Create a fresh lexer for each stream. Each write returns the complete token list,
          including the open block.
        </p>
        <pre>
          <code>{`import { createIncrementalLexer }
  from 'deltadown';

const stream = createIncrementalLexer();
stream.write('A **stream');
const tokens = stream.write('ing** reply');
const { full, tables } = stream.stats;`}</code>
        </pre>
        <p>
          Keep snapshots read-only. Call <code>update(source)</code> with a complete prefix,{' '}
          <code>end()</code> to read the latest snapshot or <code>reset()</code> to start again.
        </p>
        <h3>HTML output</h3>
        <pre>
          <code>{`import { Marked } from 'marked';

const parser = new Marked(stream.extension);
parser.parse('A **streaming** reply.');`}</code>
        </pre>
        <p>
          Use a dedicated parser for each stream. Sanitize HTML before displaying untrusted text.
        </p>
      </Dialog>
    );
  return (
    <Dialog title="Methodology" close={close}>
      <h3>Same input, same output</h3>
      <p>
        Marked {__MARKED_VERSION__} reads the whole prefix on every update. Incremental reuses
        stable blocks, rows and inline spans. Ambiguous syntax can force another full pass.
      </p>
      <p>
        Both receive identical chunks. An untimed pass checks the complete token tree and link
        definitions after every write. HTML mode also compares the exact strings.
      </p>
      <h3>Timing in your browser</h3>
      <p>
        A dedicated worker runs five pairs in alternating order. Each curve comes from the run with
        the median total for that parser. Short runs average up to 32 fresh streams to reduce timer
        noise.
      </p>
      <p>
        Speedup divides Marked time by incremental time. Below 1× means incremental took longer.
        Browser load and timer precision can change the result.
      </p>
      <h3>What counts</h3>
      <p>
        Tokens measures lexing. HTML includes rendering the entire string through the Marked hook.
        Both exclude network requests, layout and painting.
      </p>
      <p>
        Chunk sizes and lexer input use UTF-16 code units. The replay counts block and inline scans,
        table rule probes and cell parsing. Zero means the fast path avoided a Marked call.
      </p>
    </Dialog>
  );
}
