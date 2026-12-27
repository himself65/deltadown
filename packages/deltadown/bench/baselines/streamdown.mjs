import { marked } from 'marked';
import { parseMarkdownIntoBlocks, resetBenchmarkCache } from './.streamdown-qwen/streamdown.mjs';

// The actual upstream operation returns raw block strings.
export function create() {
  let source = '';
  resetBenchmarkCache();
  return {
    write(chunk) {
      source += chunk;
      return parseMarkdownIntoBlocks(source);
    },
    reset() {
      source = '';
      resetBenchmarkCache();
    },
  };
}

// Separate adapter experiment. Streamdown itself does not produce a Marked AST.
// Reuse unchanged leading strings by position. Keep def resolution document-wide.
export function createWithMarked() {
  resetBenchmarkCache();
  let prior = [];
  let groups = [];
  let source = '';
  return {
    write(chunk) {
      source += chunk;
      const blocks = parseMarkdownIntoBlocks(source);
      if (blocks.length === 1 || source.includes(']:')) {
        prior = [];
        groups = [];
        return marked.lexer(source);
      }
      let kept = 0;
      while (kept < blocks.length && prior[kept] === blocks[kept]) kept++;
      groups.length = kept;
      for (let i = kept; i < blocks.length; i++) groups.push(marked.lexer(blocks[i]));
      prior = blocks;
      const tokens = [];
      for (const group of groups) {
        for (const token of group) tokens.push(token);
      }
      tokens.links = Object.create(null);
      return tokens;
    },
    reset() {
      resetBenchmarkCache();
      prior = [];
      groups = [];
      source = '';
    },
  };
}
