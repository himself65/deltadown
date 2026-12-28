'use client';
/* oxlint-disable @eslint-react/no-array-index-key -- Rows and cells keep their place. */
import { type DrawToken, Markdown } from '@deltadown/react';
import { decode } from 'deltadown/view';
import type { Tokens } from 'marked';
import { useEffect, useState } from 'react';
import { pick } from '@/lib/i18n';

/** The sample on the page for React has the same function. */
const token: DrawToken = (token, draw) => {
  if (token.type === 'link') {
    const { text } = token as Tokens.Link;
    const href = decode((token as Tokens.Link).href);
    // Only links such as [1](https://…) are sources.
    if (!/^\d+$/.test(text) || !href.startsWith('https://')) return undefined;
    return <a className="source" href={href}>{href.split('/')[2]}</a>;
  }
  if (token.type === 'table') {
    const { header, rows } = token as Tokens.Table;
    return (
      <ul className="cards">
        {rows.map((cells, i) => (
          <li key={i}>
            {cells.map((cell, j) => (
              <p key={j}><small>{draw(header[j]?.tokens ?? [])}</small> {draw(cell.tokens)}</p>
            ))}
          </li>
        ))}
      </ul>
    );
  }
  return undefined;
};

export function TokenDemoRun({ locale, text }: { locale: string; text: string }) {
  const [end, setEnd] = useState(text.length);
  const [own, setOwn] = useState(true);
  const streaming = end < text.length;
  useEffect(() => {
    if (!streaming) return;
    const timer = setTimeout(() => { setEnd(end + 4); }, 24);
    return () => { clearTimeout(timer); };
  }, [end, streaming]);
  return (
    <div className="token-demo not-prose">
      <div className="token-demo-bar">
        <button type="button" onClick={() => { setEnd(streaming ? text.length : 1); }}>
          {streaming ? pick(locale, { en: 'Show all', zh: '直接看完' }) : pick(locale, { en: 'Play', zh: '播放' })}
        </button>
        <label>
          <input type="checkbox" checked={own} onChange={(event) => { setOwn(event.target.checked); }} />
          {pick(locale, { en: 'With the function', zh: '使用这个函数' })}
        </label>
      </div>
      <div className="deltadown">
        <Markdown token={own ? token : undefined} parseIncompleteMarkdown={streaming}>
          {text.slice(0, end)}
        </Markdown>
      </div>
    </div>
  );
}
