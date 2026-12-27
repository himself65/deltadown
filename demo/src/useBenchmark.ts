import { useEffect, useState } from 'react';
import type { Request, Response } from './engine/types.ts';

type Status = Response | { type: 'cancelled' };
const initial = { type: 'progress', completed: 0, total: 0 } as const;

export function useBenchmark(request: Request) {
  const [last, setLast] = useState<{ request: Request; status: Status }>();
  // Only display the result of the exact request that owns the current controls.
  const status = last?.request === request ? last.status : initial;
  const running = status.type === 'progress';
  useEffect(() => {
    if (!running) return;
    let active = true;
    const worker = new Worker(new URL('./engine/worker.ts', import.meta.url), { type: 'module' });
    worker.onmessage = ({ data }: MessageEvent<Response>) => {
      if (active) setLast({ request, status: data });
    };
    worker.onerror = () => {
      if (active)
        setLast({
          request,
          status: { type: 'error', message: 'Could not run the benchmark worker.' },
        });
    };
    worker.postMessage(request);
    return () => {
      active = false;
      worker.terminate();
    };
  }, [request, running]);

  function stop() {
    setLast({ request, status: { type: 'cancelled' } });
  }
  return { status, running, stop };
}
