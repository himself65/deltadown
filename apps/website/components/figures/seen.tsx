'use client';
import { type ReactNode, useEffect, useRef, useState } from 'react';
import { must } from '@/lib/must';

/** A list that starts its animations once the reader can see it. */
export function Seen({ className, children }: { className: string; children: ReactNode }) {
  const [seen, setSeen] = useState(false);
  const ref = useRef<HTMLUListElement>(null);
  useEffect(() => {
    const view = new IntersectionObserver(([entry]) => {
      if (!entry?.isIntersecting) return;
      view.disconnect();
      setSeen(true);
    }, { rootMargin: '0px 0px -30% 0px' });
    view.observe(must(ref.current));
    return () => { view.disconnect(); };
  }, []);
  return <ul ref={ref} className={className} data-seen={seen || undefined}>{children}</ul>;
}
