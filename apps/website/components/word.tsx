'use client';
import { useEffect, useRef, useState } from 'react';
import { must } from '@/lib/must';

/** The name. On the first page, "delta" falls on the "mark" of "markdown": see `.word` in global.css. */
export const Word = () => <span className="word"><span>delta</span><span>down</span></span>;

/** The name at the end of the first page. It waits until the reader can see it. */
export function LastWord() {
  const [seen, setSeen] = useState(false);
  const ref = useRef<HTMLParagraphElement>(null);
  useEffect(() => {
    const view = new IntersectionObserver(([entry]) => {
      if (!entry || entry.intersectionRatio < 0.6) return;
      view.disconnect();
      setSeen(true);
    }, { threshold: 0.6 });
    view.observe(must(ref.current));
    return () => { view.disconnect(); };
  }, []);
  return <p ref={ref} aria-hidden data-seen={seen || undefined}><Word /></p>;
}
