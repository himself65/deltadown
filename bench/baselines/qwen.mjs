import * as qwen from './.streamdown-qwen/qwen.mjs';
import * as stock from './.streamdown-qwen/qwen-stock.mjs';

function stream(api) {
  let state = api.createStreamingMarkdownLexerState();
  let source = '';
  api.clearMarkdownTokenCache?.();
  return {
    write(chunk) {
      source += chunk;
      return api.lexStreamingMarkdown(source, state);
    },
    reset() {
      source = '';
      state = api.createStreamingMarkdownLexerState();
      api.clearMarkdownTokenCache?.();
    },
  };
}

// The native CLI consumes Token[] and drops the list's .links.
export function create() {
  return stream(qwen);
}

// Stock Marked. Only the direct full-source fallback can retain .links.
export function createStock() {
  return stream(stock);
}
