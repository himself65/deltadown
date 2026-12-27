'use client';
import { type KeyboardEvent, type ReactNode, useId, useState } from 'react';

/** The code for one framework at a time. */
export function Frameworks({ label, items }: { label: string; items: { name: string; code: ReactNode }[] }) {
  const [picked, setPicked] = useState(0);
  const id = useId();
  const onKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    const move = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[event.key];
    if (!move) return;
    event.preventDefault();
    const next = (picked + move + items.length) % items.length;
    setPicked(next);
    document.getElementById(`${id}-${String(next)}`)?.focus();
  };
  return (
    <div className="frameworks">
      <div role="tablist" aria-label={label} onKeyDown={onKeyDown}>
        {items.map(({ name }, i) => (
          <button key={name} id={`${id}-${String(i)}`} type="button" role="tab" aria-selected={i === picked}
            aria-controls={`${id}-code`} tabIndex={i === picked ? 0 : -1} onClick={() => { setPicked(i); }}>
            {name}
          </button>
        ))}
      </div>
      <div id={`${id}-code`} role="tabpanel" aria-labelledby={`${id}-${String(picked)}`} className="home-code dark">
        {items.map(({ name, code }, i) => <div key={name} hidden={i !== picked}>{code}</div>)}
      </div>
    </div>
  );
}
