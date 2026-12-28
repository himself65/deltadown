'use client';
import { useEffect, useState } from 'react';

/** Copies a text. Without the clipboard, the button opens the text for the reader to copy. */
export function Copy({ text, label, copied }: { text: string; label: string; copied: string }) {
  const [state, setState] = useState<'idle' | 'copied' | 'manual'>('idle');
  useEffect(() => {
    if (state !== 'copied') return;
    const timer = setTimeout(() => { setState('idle'); }, 2500);
    return () => { clearTimeout(timer); };
  }, [state]);
  return (
    <>
      <button type="button" className="copy" data-copied={state === 'copied' || undefined} onClick={() => {
        navigator.clipboard.writeText(text).then(() => { setState('copied'); }, () => { setState('manual'); });
      }}>
        <svg viewBox="0 0 16 16" aria-hidden>
          <path d="M5.5 5.5v-3h8v8h-3M2.5 5.5h8v8h-8z" />
          <path d="m2.5 8.5 3.5 3.5 7.5-8" pathLength="1" />
        </svg>
        <span className="copy-words" aria-hidden><span>{label}</span><span>{copied}</span></span>
        <span className="sr-only" aria-live="polite">{state === 'copied' ? copied : label}</span>
      </button>
      {state === 'manual' && <textarea readOnly value={text} rows={4} aria-label={label} className="mt-2 w-full rounded bg-white p-3 text-sm text-black" />}
    </>
  );
}
