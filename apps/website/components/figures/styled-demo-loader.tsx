'use client';
import dynamic from 'next/dynamic';

/** Loads with the page that shows it: diagrams and colors are large. */
export const StyledDemoLoader = dynamic(() => import('./styled-demo-run'), {
  ssr: false,
  loading: () => <div className="styled-demo" aria-busy="true" />,
});
