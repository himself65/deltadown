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
      <button type="button" className="home-button" onClick={() => {
        navigator.clipboard.writeText(text).then(() => { setState('copied'); }, () => { setState('manual'); });
      }}>
        <span aria-live="polite">{state === 'copied' ? copied : label}</span>
      </button>
      {state === 'manual' && <textarea readOnly value={text} rows={4} aria-label={label} className="mt-2 w-full rounded bg-white p-3 text-sm" />}
    </>
  );
}
