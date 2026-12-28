# Streaming benchmark

Run `pnpm install` then `pnpm run dev` from the project root. The React playground starts a fresh module worker for each benchmark. No service, account or analytics is required. Text is rendered as plain source. An export contains timings, sizes and counters, excluding the Markdown itself.

The demo and Node benchmark share [15 fixtures](../../packages/deltadown/fixtures/). Select **Original splits** for the recorded chunk boundaries. HTML includes full string generation. Neither mode times the DOM. A separate warmup compares every prefix. Each displayed line comes from the median-total replay of five alternating pairs. Very fast runs average multiple fresh streams within a round. The JSON records those counts. Timings vary with hardware, browser timers and load.

## Host on a subpage

```sh
pnpm run build:demo
pnpm --filter @deltadown/demo run preview
```

Serve the contents of `apps/demo/dist/` as static files under a directory ending in a slash, for example `/lab/markdown/`. Script, worker, font and icon paths are relative. Keep the license files. For hosts that strip the final slash, explicitly set the mount path.

```sh
pnpm run build:demo --base /lab/markdown/
```

Mount the output at that path and map the exact route to its `index.html`. Serve the worker as JavaScript and allow same-origin workers. Test the nested path after deployment. `pnpm run test:e2e` builds and checks a nested URL locally. No deployment is attached to this repository.
