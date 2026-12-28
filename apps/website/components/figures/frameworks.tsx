'use client';
import { createContext, type KeyboardEvent, type ReactNode, use, useId, useMemo, useState } from 'react';
import { Copy } from '../copy';

const PickedContext = createContext<{ picked: number; setPicked: (index: number) => void }>({ picked: 0, setPicked: () => undefined });

/** The install command and the code show the same framework. */
export function FrameworkChoice({ children }: { children: ReactNode }) {
  const [picked, setPicked] = useState(0);
  return <PickedContext value={useMemo(() => ({ picked, setPicked }), [picked])}>{children}</PickedContext>;
}

/** The command that installs the packages for the chosen framework. */
export function Install({ label, items, copy, copied }: {
  label: string;
  items: { name: string; package: string }[];
  copy: string;
  copied: string;
}) {
  const { picked, setPicked } = use(PickedContext);
  const id = useId();
  const command = 'npm i marked@18 deltadown';
  const name = items[picked]?.package;
  const chosen = name ? ` ${name}` : '';
  return (
    <div className="install">
      <fieldset>
        <legend className="sr-only">{label}</legend>
        {items.map((item, i) => (
          <label key={item.name}>
            <input type="radio" name={id} className="sr-only" checked={i === picked} onChange={() => { setPicked(i); }} />
            {item.name}
          </label>
        ))}
      </fieldset>
      <div className="install-command">
        {/* The space is outside the span: an inline block drops a space at its start. */}
        <code>{command} <span key={name}>{name}</span></code>
        <Copy text={command + chosen} label={copy} copied={copied} />
      </div>
    </div>
  );
}

/** The code for one framework at a time. */
export function Frameworks({ label, items }: { label: string; items: { name: string; code: ReactNode }[] }) {
  const { picked, setPicked } = use(PickedContext);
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
