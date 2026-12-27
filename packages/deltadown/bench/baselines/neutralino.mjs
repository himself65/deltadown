import { fetchPinned } from './pinned-source.mjs';

const root = new URL('./.neutralino/', import.meta.url);
export const revisions = { neutralino: 'bigbatmanorg/neutralino-python/f314d6009857a65a2ff5f99988c586a2d8557347' };
await fetchPinned(root, revisions.neutralino, {
  'renderer/src/editors/streaming/markdown.ts':
    '5b05c29983e898de356c3ad90bb01066d66b0c58470ba01c213c1af977af1465',
  LICENSE: '388231ec9875489b68347c8d2fd55ed2643767fec702ba615a897bea97afce58',
});
const { MarkdownStreamer } = await import(new URL('markdown.ts', root));

export function neutralino() {
  const stream = new MarkdownStreamer((value) => value);
  let committed = '';
  return {
    stream,
    update(chunk) {
      stream.append(chunk);
      const { settled, tail } = stream.update();
      for (const html of settled) committed += html;
      return committed + tail;
    },
  };
}
