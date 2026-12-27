import { BookOpen, ChevronDown, CodeXml, FilePenLine, Moon, Play, Square, Sun } from 'lucide-react';
import { StrictMode, useMemo, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { Guide, InputDialog } from './Dialog.tsx';
import type { Request } from './engine/types.ts';
import { defaultInput, examples, type Input, sizes, split } from './inputs.ts';
import { Prompt } from './Prompt.tsx';
import { Results } from './Results.tsx';
import { useBenchmark } from './useBenchmark.ts';
import './style.css';

type Mode = Request['mode'];
type Modal = 'method' | 'api' | 'input';
interface Settings {
  input: Input;
  size: number;
  mode: Mode;
}

function Controls({
  settings,
  change,
  edit,
  running,
  toggle,
}: {
  settings: Settings;
  change: (next: Settings) => void;
  edit: () => void;
  running: boolean;
  toggle: () => void;
}) {
  const { input, size, mode } = settings;
  return (
    <div className="controls">
      <div className="workload">
        <label htmlFor="sample">Sample</label>
        <div className="input-row">
          <div className="field">
            <select
              id="sample"
              value={input.id}
              onChange={(event) => {
                const next = examples.find((sample) => sample.id === event.target.value);
                if (next) change({ ...settings, input: next });
                else edit();
              }}
            >
              {examples.map((sample) => (
                <option key={sample.id} value={sample.id}>
                  {sample.label}
                </option>
              ))}
              <option value="custom">Custom Markdown</option>
            </select>
            <ChevronDown size={15} />
          </div>
          <button
            type="button"
            className="edit"
            aria-label="Edit Markdown"
            title="Edit Markdown"
            onClick={edit}
          >
            <FilePenLine size={17} />
          </button>
        </div>
      </div>
      <div className="chunk-size">
        <label htmlFor="size">Chunk size</label>
        <div className="field">
          <select
            id="size"
            value={size}
            onChange={(e) => {
              change({ ...settings, size: Number(e.target.value) });
            }}
          >
            {input.id !== 'custom' && <option value={0}>Original splits</option>}
            {sizes.map((s) => (
              <option key={s} value={s}>
                {s} units
              </option>
            ))}
          </select>
          <ChevronDown size={15} />
        </div>
      </div>
      <fieldset>
        <legend>Output</legend>
        <div className="mode">
          {(['tokens', 'html'] as const).map((value) => (
            <button
              type="button"
              key={value}
              onClick={() => {
                change({ ...settings, mode: value });
              }}
              aria-pressed={mode === value}
            >
              {value === 'html' ? 'HTML' : 'Tokens'}
            </button>
          ))}
        </div>
      </fieldset>
      <button type="button" className="primary" onClick={toggle}>
        {running ? (
          <Square size={13} fill="currentColor" />
        ) : (
          <Play size={15} fill="currentColor" />
        )}
        {running ? 'Stop' : 'Run benchmark'}
      </button>
    </div>
  );
}

function Benchmark({
  settings,
  change,
  edit,
}: {
  settings: Settings;
  change: (next: Settings) => void;
  edit: () => void;
}) {
  const { input, mode } = settings;
  const request = useMemo(() => {
    const { size, input, mode } = settings;
    return { chunks: size ? split(input.text, size) : input.chunks, mode };
  }, [settings]);
  const { status, running, stop } = useBenchmark(request);
  const toggle = running
    ? stop
    : () => {
        change({ ...settings });
      };
  return (
    <>
      <Controls settings={settings} change={change} edit={edit} running={running} toggle={toggle} />
      {status.type === 'result' ? (
        <Results chunks={request.chunks} mode={mode} result={status.result} name={input.id} />
      ) : (
        <div className="waiting" role="status">
          {status.type === 'progress' ? (
            <>
              <span>
                {!status.completed
                  ? 'Checking every prefix…'
                  : status.completed === 1
                    ? 'Calibrating timers…'
                    : 'Timing both parsers…'}
              </span>
              <progress max={status.total || 1} value={status.completed} />
            </>
          ) : status.type === 'error' ? (
            status.message
          ) : (
            'Benchmark stopped.'
          )}
        </div>
      )}
    </>
  );
}

function App() {
  const [light, setLight] = useState(false);
  const [modal, setModal] = useState<Modal>();
  if (!defaultInput) throw new Error('Default sample unavailable');
  const [settings, setSettings] = useState<Settings>({
    input: defaultInput,
    size: 128,
    mode: 'tokens',
  });
  const close = () => {
    setModal(undefined);
  };
  return (
    <div className="page" data-theme={light ? 'light' : 'dark'}>
      <header className="site">
        <div className="wrap">
          <div className="brand">
            <img src={`${import.meta.env.BASE_URL}mark.svg`} width="29" height="29" alt="" />
            deltadown
          </div>
          <nav>
            <button
              type="button"
              aria-label="Methodology"
              onClick={() => {
                setModal('method');
              }}
            >
              <BookOpen size={16} />
              <span>Methodology</span>
            </button>
            <button
              type="button"
              aria-label="API guide"
              onClick={() => {
                setModal('api');
              }}
            >
              <CodeXml size={17} />
              <span>API guide</span>
            </button>
            <button
              type="button"
              className="theme"
              aria-label={`Switch to ${light ? 'dark' : 'light'} theme`}
              onClick={() => {
                setLight(!light);
              }}
            >
              {light ? <Moon size={18} /> : <Sun size={18} />}
            </button>
          </nav>
        </div>
      </header>
      <main className="wrap">
        <div className="intro">
          <div>
            <h1>Streaming benchmark</h1>
            <p>Compare full and incremental Markdown parsing in your browser.</p>
          </div>
          <Prompt />
        </div>
        <Benchmark
          settings={settings}
          change={setSettings}
          edit={() => {
            setModal('input');
          }}
        />
      </main>
      <footer className="wrap">
        <span>deltadown</span>
        <span>Marked {__MARKED_VERSION__}</span>
      </footer>
      {modal === 'input' ? (
        <InputDialog
          text={settings.input.text}
          close={close}
          apply={(text) => {
            setSettings({
              ...settings,
              input: { id: 'custom', label: 'Custom Markdown', chunks: [], text },
              size: settings.size || 128,
            });
            close();
          }}
        />
      ) : (
        modal && <Guide type={modal} close={close} />
      )}
    </div>
  );
}

const root = document.getElementById('root');
if (root)
  createRoot(root).render(
    <StrictMode>
      <App />
    </StrictMode>,
  );
