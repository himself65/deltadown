import { marked } from 'marked';
import { createIncrementalLexer } from 'marked-incremental';
import { create as vecto } from './baselines/vecto.mjs';
import { create as main } from './baselines/vecto-main.mjs';
import { create as hawk } from './baselines/hawk.mjs';
import { create as split, createWithMarked } from './baselines/streamdown.mjs';
import { create as qwen, createStock } from './baselines/qwen.mjs';

import { createIncrementalLexer as previous } from './baselines/.prior/dist/index.js';

function full() {
  let document = '';
  return {
    write(s) {
      document += s;
      return marked.lexer(document);
    },
  };
}
export const arms = {
  full,
  previous,
  incremental: createIncrementalLexer,
  vecto,
  'vecto-main': main,
  hawk,
  'qwen-cli': qwen,
  'qwen-stock': createStock,
  'split-marked': createWithMarked,
  split,
};
