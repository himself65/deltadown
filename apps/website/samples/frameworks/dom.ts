import { createIncrementalLexer } from 'deltadown';
import DOMPurify from 'dompurify';
import { Marked, type Token } from 'marked';

const stream = createIncrementalLexer();
const marked = new Marked();
let shown: Token[] = [];

export function write(chunk: string, root: HTMLElement) {
  const tokens = stream.write(chunk);
  for (const [i, token] of tokens.entries()) {
    if (token === shown[i]) continue;
    const block = document.createElement('div');
    block.innerHTML = DOMPurify.sanitize(marked.parser([token]));
    if (root.children[i]) root.children[i].replaceWith(block);
    else root.append(block);
  }
  while (root.children.length > tokens.length) root.lastElementChild?.remove();
  shown = tokens;
}
