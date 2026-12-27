import { createMarkdown } from '@deltadown/dom';
import '@deltadown/dom/styles.css';

export async function show(root: HTMLElement, stream: AsyncIterable<string>) {
  root.className = 'deltadown';
  const answer = createMarkdown(root);
  for await (const chunk of stream) answer.write(chunk);
  answer.end();
}
