import { Check, Copy } from 'lucide-react';
import { useEffect, useState } from 'react';

const prompt =
  'Speed up streaming Markdown in this project by following https://github.com/himself65/deltadown to install and integrate the library, verify every prefix against Marked, and report before-and-after timings.';

export function Prompt() {
  const [state, setState] = useState<'idle' | 'copied' | 'manual'>('idle');
  useEffect(() => {
    if (state !== 'copied') return;
    const id = setTimeout(() => {
      setState('idle');
    }, 2500);
    return () => {
      clearTimeout(id);
    };
  }, [state]);
  async function copy() {
    try {
      await navigator.clipboard.writeText(prompt);
      setState('copied');
    } catch {
      setState('manual');
    }
  }
  return (
    <div className="install">
      <button
        className="copy"
        type="button"
        onClick={() => {
          void copy();
        }}
        title={prompt}
      >
        {state === 'copied' ? <Check size={16} /> : <Copy size={16} />}
        <span aria-live="polite">
          {state === 'copied' ? 'Prompt copied' : 'Copy install prompt'}
        </span>
      </button>
      {state === 'manual' && (
        <textarea
          readOnly
          aria-label="Install prompt"
          value={prompt}
          onFocus={(e) => {
            e.currentTarget.select();
          }}
        />
      )}
    </div>
  );
}
