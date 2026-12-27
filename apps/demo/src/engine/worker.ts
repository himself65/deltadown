import { measure } from './measure.ts';
import type { Request, Response } from './types.ts';

function send(message: Response) {
  self.postMessage(message);
}

self.onmessage = ({ data }: MessageEvent<Request>) => {
  try {
    const result = measure(data, (completed, total) => {
      send({ type: 'progress', completed, total });
    });
    send({ type: 'result', result });
  } catch (error) {
    send({ type: 'error', message: error instanceof Error ? error.message : String(error) });
  }
};
