import { CheckCheck, CircleAlert, Download, Pause, Play, RotateCcw } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { Chart } from './Chart.tsx';
import type { Request, Result } from './engine/types.ts';
import { count, ms, speed } from './format.ts';

function Summary({ result }: { result: Result }) {
  const full = result.stock.at(-1) ?? 0;
  const fast = result.incremental.at(-1) ?? 0;
  const ratio = result.mismatch === null ? speed(full, fast) : null;
  return (
    <aside className="summary" aria-live="polite">
      <div>
        <h2>Speedup</h2>
        <div className="ratio">
          {ratio ? (
            <>
              {ratio}
              <span>×</span>
            </>
          ) : (
            '—'
          )}
        </div>
        <div className="summary-label">
          {result.mismatch !== null
            ? 'Outputs differ'
            : !ratio
              ? 'Below timer resolution'
              : full < fast
                ? 'Incremental took longer'
                : full === fast
                  ? 'Same measured time'
                  : `${ms(full - fast)} saved per stream`}
        </div>
      </div>
      <dl className="durations">
        <div>
          <dt>
            <i className="stock" />
            Marked
          </dt>
          <dd>{ms(full)}</dd>
        </div>
        <div>
          <dt>
            <i className="inc" />
            Incremental
          </dt>
          <dd>{ms(fast)}</dd>
        </div>
      </dl>
      {result.mismatch === null ? (
        <span className="match">
          <CheckCheck size={17} />
          {result.stock.length === 1
            ? '1 output matches'
            : `All ${count(result.stock.length)} outputs match`}
        </span>
      ) : (
        <span className="mismatch">
          <CircleAlert size={16} />
          Mismatch at chunk {result.mismatch}
        </span>
      )}
    </aside>
  );
}

function Trace({ source, delta, units }: { source: string; delta: string; units: number }) {
  const logRef = useRef<HTMLElement>(null);
  useEffect(() => {
    const element = logRef.current;
    if (!element || !source) return;
    const follow = () => {
      element.scrollTop = element.scrollHeight;
    };
    follow();
    const resize = new ResizeObserver(follow);
    resize.observe(element);
    return () => {
      resize.disconnect();
    };
  }, [source]);
  return (
    <div className="trace">
      {/* biome-ignore lint/a11y/noNoninteractiveTabindex: keyboard users need to scroll the source independently. */}
      <section ref={logRef} className="source" tabIndex={0} aria-label="Markdown stream">
        <code>
          {source.slice(0, source.length - delta.length)}
          <mark>{delta}</mark>
        </code>
      </section>
      <div className="work">
        <h3>
          Lexer input <span>UTF-16 units</span>
        </h3>
        <div className="stock">
          <span>Marked</span>
          <b>{count(source.length)}</b>
          <div className="track">
            <i
              style={{
                width: `${String((100 * source.length) / Math.max(units, source.length))}%`,
              }}
            />
          </div>
        </div>
        <div className="inc">
          <span>Incremental</span>
          <b>{count(units)}</b>
          <div className="track">
            <i style={{ width: `${String((100 * units) / Math.max(units, source.length))}%` }} />
          </div>
        </div>
      </div>
    </div>
  );
}

export function Results({
  result,
  chunks,
  mode,
  name,
}: Request & { result: Result; name: string }) {
  const [current, setCurrent] = useState(chunks.length);
  const [started, setStarted] = useState(false);
  const playing = started && current < chunks.length;
  const fraction = chunks.length === 1 ? 1 : (current - 1) / (chunks.length - 1);
  function select(i: number) {
    setStarted(false);
    setCurrent(i);
  }
  useEffect(() => {
    if (!playing) return;
    const id = setTimeout(
      () => {
        setCurrent(current + 1);
        if (current + 1 >= chunks.length) setStarted(false);
      },
      Math.max(35, Math.min(200, 9000 / chunks.length)),
    );
    return () => {
      clearTimeout(id);
    };
  }, [playing, current, chunks.length]);

  function download() {
    // A local export contains measurements and offsets, never the user's text.
    const data = {
      marked: __MARKED_VERSION__,
      input: name,
      mode,
      chunkLengths: chunks.map((c) => c.length),
      ...result,
    };
    const url = URL.createObjectURL(
      new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' }),
    );
    const link = document.createElement('a');
    link.href = url;
    link.download = 'deltadown.json';
    link.click();
    setTimeout(() => {
      URL.revokeObjectURL(url);
    }, 1000);
  }
  return (
    <>
      <section className="comparison">
        <Chart result={result} current={current} onSelect={select} />
        <Summary result={result} />
      </section>
      <div className="meta">
        <span>
          Median of {result.rounds} runs <b>·</b> {count(chunks.length)} chunks <b>·</b>{' '}
          {mode === 'html' ? 'Full HTML' : 'Token output'}
        </span>
        <button type="button" onClick={download}>
          <Download size={14} />
          Export JSON
        </button>
      </div>
      <section className="inspector">
        <div className="inspect-heading">
          <h2>Stream replay</h2>
          <div className="playback">
            <button
              type="button"
              disabled={chunks.length === 1}
              aria-label={playing ? 'Pause replay' : 'Play replay'}
              onClick={() => {
                if (current === chunks.length) setCurrent(1);
                setStarted(!playing);
              }}
            >
              {playing ? (
                <Pause size={15} fill="currentColor" />
              ) : current === chunks.length ? (
                <RotateCcw size={16} />
              ) : (
                <Play size={15} fill="currentColor" />
              )}
            </button>
            <input
              type="range"
              min={1}
              max={chunks.length}
              step={1}
              value={current}
              aria-label="Chunk"
              onChange={(e) => {
                select(e.target.valueAsNumber);
              }}
              style={{
                background: `linear-gradient(to right, var(--accent) ${String(100 * fraction)}%,var(--rule) ${String(100 * fraction)}%)`,
              }}
            />
            <span>
              Chunk {current} / {chunks.length}
            </span>
          </div>
        </div>
        <Trace
          source={chunks.slice(0, current).join('')}
          delta={chunks[current - 1] ?? ''}
          units={result.units[current - 1] ?? 0}
        />
        <p>
          Highlighted text arrived in this chunk. The bars show how much text each lexer received on
          this update.
        </p>
      </section>
    </>
  );
}
