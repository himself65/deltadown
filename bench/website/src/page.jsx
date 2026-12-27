import Message from 'message';
import { flushSync } from 'react-dom';
import { createRoot } from 'react-dom/client';

let root;

window.start = () => {
  root?.unmount();
  root = createRoot(document.getElementById('message'));
};

/** Draws the text so far. Returns the milliseconds until it is in the DOM. */
window.show = (text) => {
  const start = performance.now();
  flushSync(() => root.render(<Message text={text} />));
  return performance.now() - start;
};
