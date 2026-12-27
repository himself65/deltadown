import { useState } from 'react';
import type { Result } from './engine/types.ts';
import { ms } from './format.ts';

function scale(max: number) {
  if (max <= 0) return 1;
  const exponent = 10 ** Math.floor(Math.log10(max / 4));
  return Math.ceil(max / (4 * exponent)) * exponent * 4;
}

export function Chart({
  result,
  current,
  onSelect,
}: {
  result: Result;
  current: number;
  onSelect: (index: number) => void;
}) {
  const { stock, incremental } = result;
  const length = stock.length;
  const max = scale(Math.max(stock.at(-1) ?? 0, incremental.at(-1) ?? 0));
  const [hovered, setHovered] = useState<number>();
  const selected = hovered ?? current;
  const x = (i: number) => (i / length) * 100;
  const y = (t: number) => (1 - t / max) * 100;
  const plot = (times: number[]) =>
    `M0 100 ${times.map((t, i) => `L${String(x(i + 1))} ${String(y(t))}`).join(' ')}`;
  const stockPath = plot(stock);
  const incPath = plot(incremental);
  const ticks = Math.min(length, 5);
  const points = Array.from({ length: ticks + 1 }, (_, i) => Math.round((length * i) / ticks));
  function index(event: React.MouseEvent<HTMLButtonElement>) {
    const bounds = event.currentTarget.getBoundingClientRect();
    return Math.max(
      1,
      Math.min(length, Math.round(((event.clientX - bounds.left) * length) / bounds.width)),
    );
  }
  return (
    <div className="chart">
      <div className="chart-heading">
        <h2>Cumulative time</h2>
        <div className="legend">
          <span>
            <i className="stock" />
            Marked
          </span>
          <span>
            <i className="inc" />
            Incremental
          </span>
        </div>
      </div>
      <div className="plot">
        {[4, 3, 2, 1, 0].map((tick) => (
          <span className="gridline" key={tick} style={{ top: `${String((4 - tick) * 25)}%` }}>
            <span>{Number(((tick * max) / 4).toPrecision(3))} ms</span>
          </span>
        ))}
        {points.map((point) => (
          <span className="tick" style={{ left: `${String(x(point))}%` }} key={point}>
            <span>{point}</span>
          </span>
        ))}
        <svg aria-hidden="true" viewBox="0 0 100 100" preserveAspectRatio="none">
          <defs>
            <linearGradient id="time-area" x1="0" x2="0" y1="0" y2="1">
              <stop offset="0" stopColor="var(--stock)" stopOpacity=".22" />
              <stop offset="1" stopColor="var(--stock)" stopOpacity=".02" />
            </linearGradient>
          </defs>
          <path d={`${stockPath} L100 100 Z`} fill="url(#time-area)" />
          <path
            d={stockPath}
            fill="none"
            stroke="var(--stock)"
            strokeWidth="2.35"
            vectorEffect="non-scaling-stroke"
          />
          <path
            d={incPath}
            fill="none"
            stroke="var(--accent)"
            strokeWidth="2.35"
            vectorEffect="non-scaling-stroke"
          />
        </svg>
        <div className="cursor" style={{ left: `${String(x(selected))}%` }}>
          <i className="stock" style={{ top: `${String(y(stock[selected - 1] ?? 0))}%` }} />
          <i className="inc" style={{ top: `${String(y(incremental[selected - 1] ?? 0))}%` }} />
        </div>
        <button
          type="button"
          className="scrub"
          aria-label="Select a chunk on the time chart"
          aria-describedby="chart-description"
          onMouseMove={(e) => {
            setHovered(index(e));
          }}
          onMouseLeave={() => {
            setHovered(undefined);
          }}
          onClick={(e) => {
            onSelect(e.detail ? index(e) : (current % length) + 1);
          }}
          onKeyDown={(e) => {
            if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') {
              e.preventDefault();
              onSelect(Math.min(length, Math.max(1, current + (e.key === 'ArrowLeft' ? -1 : 1))));
            }
          }}
        />
        {hovered !== undefined && hovered > 0 && (
          <div
            className={`tooltip ${x(hovered) > 50 ? 'flip' : ''}`}
            style={{ left: `${String(x(hovered))}%` }}
          >
            Chunk {hovered}
            <span className="stock">
              Marked <b>{ms(stock[hovered - 1] ?? 0)}</b>
            </span>
            <span className="inc">
              Incremental <b>{ms(incremental[hovered - 1] ?? 0)}</b>
            </span>
          </div>
        )}
      </div>
      <div className="axis" id="chart-description">
        Chunks received
      </div>
    </div>
  );
}
