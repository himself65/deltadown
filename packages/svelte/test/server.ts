import { svelte } from '@sveltejs/vite-plugin-svelte';
import { createServer } from 'vite';
import type { TestProject } from 'vitest/node';

declare module 'vitest' {
  interface ProvidedContext {
    pages: Record<string, string>;
  }
}

/** The tests run what is made for the browser. This runs what is made for the server, before them. */
export default async function setup(project: TestProject) {
  const server = await createServer({
    root: import.meta.dirname,
    configFile: false,
    logLevel: 'error',
    plugins: [svelte({ configFile: false })],
    // With hot reload, Svelte writes other comments than the browser side of the tests expects.
    server: { middlewareMode: true, hmr: false, ws: false, watch: null },
    optimizeDeps: { noDiscovery: true },
  });
  try {
    const { pages } = (await server.ssrLoadModule('/render.ts')) as typeof import('./render.js');
    project.provide('pages', pages);
  } finally {
    await server.close();
  }
}
